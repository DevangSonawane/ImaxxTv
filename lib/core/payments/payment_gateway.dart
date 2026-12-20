import 'dart:async';

import 'package:razorpay_flutter/razorpay_flutter.dart';

/// Razorpay is on in the phone app. Google Play and the App Store reject apps that sell
/// subscriptions with an outside payment method, so build those with
/// `--dart-define=RAZORPAY=false`: plan, billing, invoices and cancel stay, buying goes.
const paymentsInApp = bool.fromEnvironment('RAZORPAY', defaultValue: true);

/// What Razorpay hands back after a successful payment.
class GatewayReceipt {
  const GatewayReceipt({required this.paymentId, required this.signature, this.orderId, this.subscriptionId});
  final String paymentId, signature;
  final String? orderId, subscriptionId;
}

/// The payment window closed without a payment.
class GatewayException implements Exception {
  const GatewayException(this.message, {this.cancelled = false});
  final String message;

  /// The user closed it, rather than a payment failing.
  final bool cancelled;

  @override
  String toString() => message;
}

/// Opens the payment window. Tests replace it.
abstract class PaymentGateway {
  /// [options]: `checkout` from our API, passed on unchanged. Throws [GatewayException].
  Future<GatewayReceipt> pay(Map<String, dynamic> options);
}

class RazorpayGateway implements PaymentGateway {
  @override
  Future<GatewayReceipt> pay(Map<String, dynamic> options) async {
    final done = Completer<GatewayReceipt>();
    void fail(GatewayException e) {
      if (!done.isCompleted) done.completeError(e);
    }

    final razorpay = Razorpay();
    razorpay.on(Razorpay.EVENT_PAYMENT_SUCCESS, (PaymentSuccessResponse r) {
      final data = r.data ?? const {};
      if (!isFor(data, options)) return;
      final receipt = receiptFrom(data, options);
      if (receipt == null) return fail(const GatewayException('Payment not confirmed.'));
      if (!done.isCompleted) done.complete(receipt);
    });
    razorpay.on(Razorpay.EVENT_PAYMENT_ERROR, (PaymentFailureResponse r) {
      final cancelled = r.code == Razorpay.PAYMENT_CANCELLED;
      fail(
        GatewayException(
          cancelled
              ? 'Payment cancelled'
              : r.code == Razorpay.NETWORK_ERROR
              ? 'No connection to the payment service. Try again.'
              : 'Payment failed. You can try again.',
          cancelled: cancelled,
        ),
      );
    });
    // Left for a wallet app: Razorpay reports nothing more, the webhook grants access.
    razorpay.on(Razorpay.EVENT_EXTERNAL_WALLET, (ExternalWalletResponse r) {
      fail(GatewayException('Finish the payment in ${r.walletName ?? 'your wallet app'}.'));
    });
    try {
      // `open` is fire-and-forget: without this zone a platform error would leave us waiting.
      runZonedGuarded(
        () => razorpay.open(options),
        (_, _) => fail(const GatewayException('The payment window could not be opened. Try again.')),
      );
      return await done.future;
    } finally {
      razorpay.clear();
    }
  }

  /// The SDK first replays an answer lost when Android closed the app mid-payment. That one
  /// belongs to an older payment (the webhook settled it), so it mustn't end this one.
  static bool isFor(Map<dynamic, dynamic> data, Map<String, dynamic> options) {
    bool same(String mine, String theirs) {
      final a = options[mine], b = data[theirs];
      return a == null || b == null || b == '' || a == b;
    }

    return same('order_id', 'razorpay_order_id') && same('subscription_id', 'razorpay_subscription_id');
  }

  /// Auto-renewing plans were opened with a `subscription_id`; the SDK doesn't always
  /// repeat it in its answer.
  static GatewayReceipt? receiptFrom(Map<dynamic, dynamic> data, Map<String, dynamic> options) {
    String? text(Object? v) => v is String && v.isNotEmpty ? v : null;
    final id = text(data['razorpay_payment_id']), signature = text(data['razorpay_signature']);
    if (id == null || signature == null) return null;
    return GatewayReceipt(
      paymentId: id,
      signature: signature,
      orderId: text(data['razorpay_order_id']) ?? text(options['order_id']),
      subscriptionId: text(data['razorpay_subscription_id']) ?? text(options['subscription_id']),
    );
  }
}
