import 'dart:async';

import 'package:flutter/foundation.dart';

import '../api/api_client.dart';
import '../auth/session.dart';
import 'models.dart';
import 'payment_gateway.dart';
import 'payments_api.dart';

export 'models.dart';

/// What the button on a plan card does for this account.
enum PlanAction {
  buy,

  /// On this plan without auto-renewal: paying again adds another period.
  extend,

  /// On this plan, and it renews by itself (or a change is waiting).
  current,
  change,

  /// A downgrade is waiting: no other change until it happens.
  scheduled,

  /// The current plan was given by support.
  contactSupport,
}

enum PaymentOutcome {
  /// Access is there.
  done,

  /// Paid, but our server couldn't be reached to confirm: its webhook grants access.
  confirming,
}

/// The account's plan, rentals and purchases (`GET /me/entitlements`, the single source of
/// truth on every platform) and the payment flow. Screens only render it.
class Billing extends ChangeNotifier {
  Billing({
    PaymentsApi? api,
    PaymentGateway? gateway,
    this.canPay = paymentsInApp,
    this.retryDelay = const Duration(seconds: 2),
  }) : _ownApi = api,
       gateway = gateway ?? RazorpayGateway();

  final PaymentsApi? _ownApi;
  final PaymentGateway gateway;
  final Duration retryDelay;

  /// False in store builds: the app then shows the plan but never offers to buy one.
  final bool canPay;

  PaymentsApi get api => _ownApi ?? PaymentsApi(session.api);

  Entitlements? _entitlements;

  /// Null until loaded (or signed out).
  Entitlements? get entitlements => _entitlements;
  Subscription? get subscription => _entitlements?.subscription;
  UpcomingPlan? get upcoming => _entitlements?.upcoming;

  int _account = 0;

  /// Follows the session: loads when a profile starts watching (so a payment confirmed while
  /// the app was closed shows up), forgets everything on sign-out.
  void attach(Session s) {
    var last = s.stage;
    s.addListener(() {
      if (s.stage == last) return;
      last = s.stage;
      if (last == SessionStage.watching) unawaited(tryRefresh());
      if (last == SessionStage.signedOut) clear();
    });
  }

  void clear() {
    _account++;
    _entitlements = null;
    notifyListeners();
  }

  Future<Entitlements> refresh() async {
    final account = _account;
    final e = await api.entitlements();
    if (account == _account) {
      _entitlements = e;
      notifyListeners();
    }
    return e;
  }

  /// [refresh] that keeps what is known when the API can't be reached.
  Future<void> tryRefresh() async {
    try {
      await refresh();
    } on ApiException catch (_) {}
  }

  PlanAction actionFor(Plan p) {
    final sub = subscription;
    if (sub == null) return PlanAction.buy;
    final same = sub.plan.id == p.id;
    if (!sub.isSelfServe) return same ? PlanAction.current : PlanAction.contactSupport;
    if (same) return sub.autoRenew || upcoming != null ? PlanAction.current : PlanAction.extend;
    return upcoming != null ? PlanAction.scheduled : PlanAction.change;
  }

  /// What a television asks the phone to pay for when [p] is picked; without [p] the plan is
  /// chosen on the phone. A note instead when there is nothing to buy.
  ({PayOrder? order, String? note}) orderFor([Plan? p]) {
    final sub = subscription;
    if (sub == null) return (order: PayOrder.plan(planId: p?.id), note: null);
    const byContact = 'Your plan was given by support. Contact support to change it.';
    const waiting = 'A plan change is already scheduled.';
    if (p == null) {
      if (!sub.isSelfServe) return (order: null, note: byContact);
      return upcoming != null ? (order: null, note: waiting) : (order: const PayOrder.change(), note: null);
    }
    return switch (actionFor(p)) {
      PlanAction.buy || PlanAction.extend => (order: PayOrder.plan(planId: p.id), note: null),
      PlanAction.change => (order: PayOrder.change(planId: p.id), note: null),
      PlanAction.current => (order: null, note: 'You\'re already on this plan.'),
      PlanAction.scheduled => (order: null, note: waiting),
      PlanAction.contactSupport => (order: null, note: byContact),
    };
  }

  // ---------------------------------------------------------------- paying

  /// Finishes a checkout or plan change: nothing to do when it was granted, else the
  /// payment window, then `/checkout/verify`. Always leaves [entitlements] fresh.
  /// Throws [GatewayException] (cancelled, failed) or [ApiException].
  Future<PaymentOutcome> complete(Checkout c) async {
    try {
      if (c.isGranted) return PaymentOutcome.done;
      final receipt = await gateway.pay(c.options);
      return await _verify(c.paymentId, receipt);
    } finally {
      await tryRefresh();
    }
  }

  /// The money has moved by now, so a bad connection gets more tries (verify is safe to repeat).
  Future<PaymentOutcome> _verify(String paymentId, GatewayReceipt receipt) async {
    for (var attempt = 1; ; attempt++) {
      try {
        await api.verify(paymentId, receipt);
        return PaymentOutcome.done;
      } on ApiException catch (e) {
        final unreachable = e.code == ApiException.network || e.status >= 500;
        if (!unreachable) rethrow;
        if (attempt == 3) return PaymentOutcome.confirming;
        await Future<void>.delayed(retryDelay * attempt);
      }
    }
  }

  // ---------------------------------------------------------------- account screens

  Future<void> cancelAutopay() async {
    await api.cancelAutopay();
    await tryRefresh();
  }

  Future<Uint8List> invoice(BillingEntry e) => api.invoice(e.id);
}

/// The one billing state for the app.
Billing billing = Billing();
