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
    'MANAGED_BY_STORE' => 'You bought this plan in Google Play or the App Store. Change it there.',
    'PLAN_NOT_FOUND' => 'That plan isn\'t offered any more. Choose another one.',
    'AUTOPAY_NOT_FOUND' => 'Your plan doesn\'t renew automatically.',
    'INVOICE_NOT_FOUND' => 'There is no invoice for this payment.',
    'PLAN_CHANGE_NOT_AVAILABLE' => 'Your plan was given by support. Contact support to change it.',
    'CHANGE_ALREADY_SCHEDULED' => 'A plan change is already scheduled.',
    'SAME_PLAN' => 'You\'re already on this plan.',
    'PAY_CODE_INVALID' => 'This code has expired. Start again on your TV.',
    'PAY_CODE_USED' => 'Already paid. Continue on your TV.',
    'PLAN_REQUIRED' => 'Choose a plan first.',
    'PAY_ITEM_MISMATCH' => 'Your TV asked for something else. Check it and try again.',
    _ => null,
  };
}
