import 'dart:async';

import 'package:flutter/foundation.dart';

import '../api/api_client.dart';
import 'billing.dart';

/// Runs under a television's paywall: something may be bought in the phone app or on the
/// website without this TV's code, so it asks `GET /me/entitlements` until something new is
/// there. Payments started on this TV go through `QrCheckout`.
class UnlockWatcher extends ChangeNotifier {
  UnlockWatcher(this._billing, {this.interval = const Duration(seconds: 10)}) {
    _known = _billing.entitlements?.fingerprint;
    _timer = Timer.periodic(interval, (_) => check());
    check();
  }

  final Billing _billing;
  final Duration interval;
  late final Timer _timer;
  String? _known;
  bool _disposed = false, _checking = false;

  /// Something was bought: play again.
  bool unlocked = false;

  Future<void> check() async {
    if (_checking || unlocked || _disposed) return;
    _checking = true;
    try {
      final now = (await _billing.refresh()).fingerprint;
      if (_known != null && now != _known) unlocked = true;
      _known = now;
      if (unlocked && !_disposed) notifyListeners();
    } on ApiException catch (_) {
      // Offline or throttled: the next round tries again.
    } finally {
      _checking = false;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer.cancel();
    super.dispose();
  }
}
