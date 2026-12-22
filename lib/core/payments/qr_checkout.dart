import 'dart:async';

import 'package:flutter/foundation.dart';

import '../api/api_client.dart';
import 'billing.dart';
import 'payment_errors.dart';

/// Drives "Pay on your phone" on a television: gets a code, polls it until the phone has
/// paid, and replaces it before it runs out. Disposing it without a payment cancels the code.
class QrCheckout extends ChangeNotifier {
  QrCheckout(this._billing, this.order, {this._now = DateTime.now}) {
    start();
  }

  final Billing _billing;
  final PayOrder order;
  final DateTime Function() _now;

  /// An unscanned code this close to its end is replaced.
  static const renewBefore = Duration(seconds: 30);

  Timer? _timer;
  DateTime _expiresAt = DateTime(0);
  bool _disposed = false;
  int _run = 0;

  PayCode? code;
  PayCodeStatus status = PayCodeStatus.pending;
  String? error;

  /// Paid, and [Billing.entitlements] know about it.
  bool done = false;

  /// Starts over with a new code.
  Future<void> start() async {
    _run++;
    _timer?.cancel();
    _cancel(code);
    code = null;
    error = null;
    status = PayCodeStatus.pending;
    _notify();
    await _create();
  }

  Future<void> _create() async {
    final run = _run, old = code;
    try {
      final c = await _billing.api.createPayCode(order);
      // Left, or started over, meanwhile.
      if (_disposed || run != _run) return _cancel(c);
      _cancel(old);
      code = c;
      status = PayCodeStatus.pending;
      error = null;
      _expiresAt = _now().add(Duration(seconds: c.expiresIn));
      _pollIn(c.interval);
    } on ApiException catch (e) {
      if (_disposed || run != _run) return;
      // The code on screen still works: the next poll tries again.
      if (old != null) return _pollIn(old.interval);
      error = paymentError(e) ?? e.message;
    }
    _notify();
  }

  void _pollIn(int seconds) => _timer = Timer(Duration(seconds: seconds), _poll);

  Future<void> _poll() async {
    final run = _run, c = code!;
    PayCodeStatus now;
    try {
      now = await _billing.api.payCodeStatus(c.code);
    } on ApiException catch (e) {
      if (_disposed || run != _run) return;
      // Offline, throttled or a server hiccup: keep waiting.
      if (e.isTemporary) return _pollIn(e.retryAfter ?? c.interval);
      if (e.code != 'PAY_CODE_INVALID') {
        error = paymentError(e) ?? e.message;
        return _notify();
      }
      now = PayCodeStatus.expired;
    }
    if (_disposed || run != _run) return;
    if (now == PayCodeStatus.expired) {
      code = null;
      status = PayCodeStatus.pending;
      _notify();
      return _create();
    }
    if (now != status) {
      status = now;
      _notify();
    }
    if (now == PayCodeStatus.paid) {
      await _billing.tryRefresh();
      done = true;
      return _notify();
    }
    // Checked a moment ago, so nobody is on the page of the code that goes.
    if (now == PayCodeStatus.pending && _now().isAfter(_expiresAt.subtract(renewBefore))) return _create();
    _pollIn(c.interval);
  }

  void _cancel(PayCode? c) {
    if (c == null || status == PayCodeStatus.paid) return;
    unawaited(_billing.api.cancelPayCode(c.code).then((_) {}, onError: (_) {})); // it runs out by itself
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _cancel(code);
    super.dispose();
  }
}
