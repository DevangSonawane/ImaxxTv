import 'dart:async';

import 'package:flutter/foundation.dart';

import '../api/api_client.dart';
import 'models.dart';
import 'session.dart';

/// Drives the TV sign-in screen: gets a code, polls until the phone approves it, and
/// replaces the code when it expires. [session] changes stage once approved.
class DeviceSignIn extends ChangeNotifier {
  DeviceSignIn(this._session) {
    start();
  }

  final Session _session;
  Timer? _timer;
  bool _disposed = false;
  int _run = 0;

  DeviceCode? code;
  String? error;
  bool approved = false;

  Future<void> start() async {
    final run = ++_run;
    _timer?.cancel();
    code = null;
    error = null;
    _notify();
    try {
      final c = await _session.startDeviceCode();
      if (_disposed || run != _run) return;
      code = c;
      _schedule(run, c, DateTime.now().add(Duration(seconds: c.expiresIn)), c.interval);
    } on ApiException catch (e) {
      if (run == _run) error = e.message;
    }
    _notify();
  }

  void _schedule(int run, DeviceCode c, DateTime expiresAt, int seconds) {
    _timer = Timer(Duration(seconds: seconds), () async {
      if (DateTime.now().isAfter(expiresAt)) return start();
      var wait = c.interval;
      try {
        final s = await _session.pollDeviceCode(c.deviceCode);
        if (_disposed || run != _run) return;
        if (s == DeviceCodeStatus.expired) return await start();
        if (s == DeviceCodeStatus.approved) {
          approved = true;
          return _notify();
        }
      } on ApiException catch (e) {
        if (_disposed || run != _run) return;
        // Offline, throttled or a server hiccup: keep waiting. Anything else: the code is dead.
        if (e.code == 'RATE_LIMITED') {
          wait = e.retryAfter ?? c.interval * 2;
        } else if (e.code != ApiException.network && e.status < 500) {
          error = e.message;
          return _notify();
        }
      }
      _schedule(run, c, expiresAt, wait);
    });
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}
