import 'dart:async';

import 'package:flutter/foundation.dart';

import '../api/api_client.dart';
import '../auth/models.dart';
import '../auth/session.dart';
import 'billing.dart';

/// Drives "Scan to subscribe" on a television. The phone or the website pays; this asks
/// `GET /me/entitlements` until something new is there. It also gets the sign-in code
/// for the QR code and replaces it when it expires. The code isn't polled: the TV is
/// already signed in, only the phone needs it.
class UnlockWatcher extends ChangeNotifier {
  UnlockWatcher(this._billing, this._session, {this.interval = const Duration(seconds: 10)}) {
    _known = _billing.entitlements?.fingerprint;
    _timer = Timer.periodic(interval, (_) => check());
    check();
    _newCode();
  }

  final Billing _billing;
  final Session _session;
  final Duration interval;
  late final Timer _timer;
  Timer? _codeTimer;
  String? _known;
  bool _disposed = false, _checking = false;

  /// Null until loaded, and while the backend's activate page isn't public.
  DeviceCode? code;

  /// Something was bought: play again.
  bool unlocked = false;
  bool get checking => _checking;

  Future<void> check() async {
    if (_checking || unlocked || _disposed) return;
    _checking = true;
    _notify();
    try {
      final now = (await _billing.refresh()).fingerprint;
      if (_known != null && now != _known) unlocked = true;
      _known = now;
    } on ApiException catch (_) {
      // Offline or throttled: the next round tries again.
    } finally {
      _checking = false;
      _notify();
    }
  }

  Future<void> _newCode() async {
    try {
      final c = await _session.startDeviceCode();
      if (_disposed) return;
      code = c;
      _codeTimer = Timer(Duration(seconds: c.expiresIn), _newCode);
      _notify();
    } on ApiException catch (_) {
      // The written steps are enough without the QR code.
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer.cancel();
    _codeTimer?.cancel();
    super.dispose();
  }
}
