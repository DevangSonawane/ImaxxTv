import 'dart:typed_data';

import '../api/api_client.dart';
import 'models.dart';
import 'payment_gateway.dart';

/// Every Payments API call (PAYMENTS_API_v2.md, TV_QR_PAYMENTS_API.md). Screens use `Billing`, not this.
class PaymentsApi {
  PaymentsApi(this._api);
  final ApiClient _api;

  static Map<String, dynamic> _obj(dynamic d) => d is Map<String, dynamic> ? d : const {};
  static String _seg(String s) => Uri.encodeComponent(s);

  /// Active plans in display order (no login needed).
  Future<List<Plan>> plans() async => [
    for (final p in (await _api.get('/plans', auth: false) as List).whereType<Map<String, dynamic>>()) Plan.fromJson(p),
  ];

  Future<Entitlements> entitlements() async => Entitlements.fromJson(_obj(await _api.get('/me/entitlements')));

  // ---------------------------------------------------------------- checkout

  /// `400 COUPON_INVALID` with `details.reason`.
  Future<CouponPreview> validateCoupon(String code, String planId) async => CouponPreview.fromJson(
    code,
    _obj(await _api.post('/coupons/validate', auth: true, body: {'code': code, 'planId': planId})),
  );

  /// `409 SUBSCRIPTION_ACTIVE` (use a plan change), `409 AUTOPAY_ACTIVE`.
  Future<Checkout> buyPlan(String planId, {String? couponCode, bool autoRenew = true, bool useCoins = false}) =>
      _checkout('/checkout/subscription', {
        'planId': planId,
        'couponCode': ?couponCode,
        'autoRenew': autoRenew,
        if (useCoins) 'useCoins': true,
      });

  Future<Checkout> rent(String titleId, {bool useCoins = false}) =>
      _checkout('/checkout/rent', {'titleId': titleId, if (useCoins) 'useCoins': true});
  Future<Checkout> buy(String titleId, {bool useCoins = false}) =>
      _checkout('/checkout/buy', {'titleId': titleId, if (useCoins) 'useCoins': true});

  Future<Checkout> _checkout(String path, Map<String, dynamic> body) async =>
      Checkout.fromJson(_obj(await _api.post(path, auth: true, body: body)));

  /// Confirms a payment after Razorpay succeeded. Safe to call twice.
  Future<void> verify(String paymentId, GatewayReceipt r) =>
      _api.post('/checkout/verify', auth: true, body: _receipt(paymentId, r));

  static Map<String, dynamic> _receipt(String paymentId, GatewayReceipt r) => {
    'paymentId': paymentId,
    'razorpayPaymentId': r.paymentId,
    // One-time payments have an order, auto-renewing plans a subscription.
    if (r.subscriptionId != null) 'razorpaySubscriptionId': r.subscriptionId else 'razorpayOrderId': ?r.orderId,
    'razorpaySignature': r.signature,
  };

  // ---------------------------------------------------------------- pay on the phone: the television

  Future<PayCode> createPayCode(PayOrder order) async =>
      PayCode.fromJson(_obj(await _api.post('/checkout/qr', auth: true, body: order.toJson())));

  /// `404 PAY_CODE_INVALID` once the code is gone.
  Future<PayCodeStatus> payCodeStatus(String code) async =>
      PayCodeStatus.parse(_obj(await _api.get('/checkout/qr/${_seg(code)}'))['status']);

  Future<void> cancelPayCode(String code) => _api.delete('/checkout/qr/${_seg(code)}');

  // ---------------------------------------------------------------- pay on the phone: the phone (no sign-in)

  /// Moves the television to "Continue on your phone".
  Future<PayRequest> payRequest(String code) async =>
      PayRequest.fromJson(_obj(await _api.get('/pay/${_seg(code)}', auth: false)));

  Future<Checkout> startPayment(
    String code, {
    String? planId,
    bool? autoRenew,
    String? couponCode,
    bool useCoins = false,
  }) async => Checkout.fromJson(
    _obj(
      await _api.post(
        '/pay/${_seg(code)}/checkout',
        body: {'planId': ?planId, 'autoRenew': ?autoRenew, 'couponCode': ?couponCode, if (useCoins) 'useCoins': true},
      ),
    ),
  );

  Future<void> verifyPayment(String code, String paymentId, GatewayReceipt r) =>
      _api.post('/pay/${_seg(code)}/verify', body: _receipt(paymentId, r));

  // ---------------------------------------------------------------- plan change

  /// The cost and a ready-to-show message. Creates nothing.
  Future<PlanChange> previewChange(String planId, {required bool autoRenew}) async => PlanChange.fromJson(
    _obj(await _api.get('/subscriptions/change/preview?planId=${_seg(planId)}&autoRenew=$autoRenew')),
  );

  Future<Checkout> changePlan(String planId, {required bool autoRenew}) =>
      _checkout('/subscriptions/change', {'planId': planId, 'autoRenew': autoRenew});

  // ---------------------------------------------------------------- account screens

  /// Null when the account has no auto-renewal.
  Future<Autopay?> autopay() async {
    final d = await _api.get('/me/autopay');
    return d is Map<String, dynamic> ? Autopay.fromJson(d) : null;
  }

  /// Access continues until `accessUntil`.
  Future<void> cancelAutopay() => _api.post('/me/autopay/cancel', auth: true, body: const <String, dynamic>{});

  Future<BillingPage> billing({int page = 1, int limit = 20}) async =>
      BillingPage.fromJson(_obj(await _api.get('/me/billing?page=$page&limit=$limit')));

  /// The invoice PDF.
  Future<Uint8List> invoice(String billingId) => _api.getBytes('/me/billing/${_seg(billingId)}/invoice');
}
