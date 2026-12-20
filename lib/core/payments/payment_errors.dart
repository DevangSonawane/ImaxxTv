import '../api/api_client.dart';
import 'payment_gateway.dart';

/// What to show for a Payments API error, or null for codes that aren't about payments.
/// Branches on `code`, never on the message.
String? paymentError(Object e) {
  if (e is GatewayException) return e.message;
  if (e is! ApiException) return null;
  return switch (e.code) {
    'COUPON_INVALID' => switch (e.details?['reason']) {
      'not_found' => 'That coupon code doesn\'t exist.',
      'not_started' => 'This coupon isn\'t active yet.',
      'expired' => 'This coupon has expired.',
      'wrong_plan' => 'This coupon doesn\'t work with this plan.',
      'used_up' => 'This coupon has been fully used.',
      'already_used' => 'You\'ve already used this coupon.',
      'not_first_time' => 'This coupon is only for new subscribers.',
      _ => 'This coupon can\'t be used.',
    },
    'NOT_FOR_SALE' => 'This title can\'t be rented or bought.',
    'ALREADY_RENTED' => 'Your rental is still active.',
    'ALREADY_OWNED' => 'You already own this title.',
    'SUBSCRIPTION_ACTIVE' => 'You\'re on another plan. Change your plan instead.',
    'AUTOPAY_ACTIVE' => 'Your plan already renews automatically.',
    'INVALID_PAYMENT_SIGNATURE' ||
    'PAYMENT_MISMATCH' => 'Payment not confirmed. If money was taken, your access will appear shortly.',
    'PAYMENT_NOT_COMPLETED' => 'Payment pending or failed.',
    'PAYMENT_PROVIDER_ERROR' => 'Payment service error, try again.',
    'PAYMENTS_NOT_CONFIGURED' => 'Payments are unavailable right now.',
    'NO_SUBSCRIPTION' => 'You don\'t have a plan to change. Choose one to subscribe.',
    'PLAN_CHANGE_NOT_AVAILABLE' => 'Your plan was given by support. Contact support to change it.',
    'CHANGE_ALREADY_SCHEDULED' => 'A plan change is already scheduled.',
    'SAME_PLAN' => 'You\'re already on this plan.',
    _ => null,
  };
}
