import 'package:flutter/foundation.dart';

import '../api/api_client.dart';
import 'billing.dart';
import 'payment_errors.dart';
import 'payment_gateway.dart';

/// Pays on this phone for the account signed in on a television, by the code it shows
/// (`/pay/{code}`). Nobody has to be signed in here.
class TvPayment extends ChangeNotifier {
  TvPayment(this._billing);
  final Billing _billing;

  PayRequest? request;

  /// To pick from, when the television left the plan open.
  List<Plan> plans = const [];
  Plan? plan;
  bool autoRenew = true, useCoins = false;
  bool busy = false;
  String? error;

  /// The last page: "Done! Continue on your TV." Nothing more to do here.
  String? finished;

  /// Finished, but Razorpay's answer didn't check out: never offer to pay again.
  bool unverified = false;
  bool _disposed = false;

  static const doneMessage = 'Done! Your TV will start in a moment.';
  static const confirmingMessage =
      'Payment received. If your TV doesn\'t continue in a minute or two, check the plan or title there.';

  /// "k7qm-3xpa" → "K7QM3XPA"; null when it can't be a code.
  static String? clean(String? text) {
    final c = (text ?? '').replaceAll(RegExp('[^A-Za-z0-9]'), '').toUpperCase();
    return c.length == 8 ? c : null;
  }

  bool get forPlan => request?.item.kind == PayKind.subscription || isChange;
  bool get isChange => request?.item.kind == PayKind.change;

  /// Plan changes take neither coupons nor coins.
  bool get takesCoupon => request?.item.kind == PayKind.subscription;
  Plan? get chosenPlan => request?.item.plan ?? plan;
  bool get canPay => request != null && (!request!.choosePlan || plan != null);

  Future<void> load(String text) async {
    final code = clean(text);
    if (code == null) {
      error = 'Enter the 8-character code shown on your TV.';
      return _notify();
    }
    await _busy(() => _load(code));
  }

  Future<void> _load(String code) async {
    final r = await _billing.api.payRequest(code);
    if (r.status == PayCodeStatus.paid) {
      finished = 'Already paid. Continue on your TV.';
      return;
    }
    if (r.status == PayCodeStatus.expired) throw ApiException('PAY_CODE_INVALID', '');
    if (r.choosePlan) {
      plans = [
        for (final p in await _billing.api.plans())
          if (p.id != r.currentPlan?.id) p,
      ];
      plan = plans.where((p) => p.id == plan?.id).firstOrNull ?? (plans.length == 1 ? plans.first : null);
    }
    request = r;
  }

  void choose(Plan p) {
    plan = p;
    _notify();
  }

  void setAutoRenew(bool on) {
    autoRenew = on;
    _notify();
  }

  void setUseCoins(bool on) {
    useCoins = on;
    _notify();
  }

  Future<void> pay({String coupon = ''}) => _busy(() async {
    final r = request!, code = clean(r.code)!, typed = coupon.trim().toUpperCase();
    if (!canPay) throw ApiException('PLAN_REQUIRED', '');
    final Checkout c;
    try {
      c = await _billing.api.startPayment(
        code,
        planId: r.choosePlan ? plan!.id : null,
        autoRenew: forPlan ? autoRenew : null,
        couponCode: takesCoupon && typed.isNotEmpty ? typed : null,
        useCoins: useCoins && !isChange,
      );
    } on ApiException catch (e) {
      switch (e.code) {
        case 'PAY_CODE_USED':
          finished = paymentError(e);
          return;
        case 'ALREADY_RENTED' || 'ALREADY_OWNED':
          finished = 'You already have this title. Continue on your TV.';
          return;
        case 'PAY_ITEM_MISMATCH':
          await _load(code); // shows what the television really asked for
      }
      rethrow;
    }
    if (!c.isGranted) {
      final receipt = await _billing.gateway.pay(c.options);
      finished = await _verify(code, c.paymentId, receipt);
    } else {
      finished = doneMessage;
    }
    // Often the same account as on this phone.
    if (_billing.entitlements != null) await _billing.tryRefresh();
  });

  /// The money has moved by now: a bad connection gets more tries, and an answer we never
  /// get isn't a failure, since the webhook grants access too.
  Future<String> _verify(String code, String paymentId, GatewayReceipt receipt) async {
    for (var attempt = 1; ; attempt++) {
      try {
        await _billing.api.verifyPayment(code, paymentId, receipt);
        return doneMessage;
      } on ApiException catch (e) {
        if (e.code == 'PAY_CODE_USED') return doneMessage; // the webhook was faster
        if (e.code == 'PAY_CODE_INVALID') return confirmingMessage; // closed on the TV meanwhile
        if (e.code == 'INVALID_PAYMENT_SIGNATURE' || e.code == 'PAYMENT_MISMATCH') {
          unverified = true;
          return 'Payment could not be verified. If money was taken, your TV still gets access shortly.';
        }
        if (!e.isTemporary) rethrow;
        if (attempt == 3) return confirmingMessage;
        await Future<void>.delayed(_billing.retryDelay * attempt);
      }
    }
  }

  Future<void> _busy(Future<void> Function() work) async {
    if (busy) return;
    busy = true;
    error = null;
    _notify();
    try {
      await work();
    } on GatewayException catch (e) {
      error = e.message;
    } on ApiException catch (e) {
      error = switch (e.code) {
        'SUBSCRIPTION_ACTIVE' ||
        'AUTOPAY_ACTIVE' => 'This account already has a plan. Choose "Change plan" on your TV instead.',
        'PAYMENT_NOT_COMPLETED' => 'Payment not completed, try again.',
        'RATE_LIMITED' => 'Too many tries. Wait a moment and try again.',
        _ => paymentError(e) ?? e.message,
      };
      if (e.code == 'PAY_CODE_INVALID') request = null; // back to the code box
    } finally {
      busy = false;
      _notify();
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
