import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:imaxxtv/core/api/api_client.dart';
import 'package:imaxxtv/core/auth/session.dart';
import 'package:imaxxtv/core/auth/token_store.dart';
import 'package:imaxxtv/core/catalogue/catalogue_repository.dart';
import 'package:imaxxtv/core/payments/billing.dart';
import 'package:imaxxtv/core/payments/payment_errors.dart';
import 'package:imaxxtv/core/payments/payment_gateway.dart';
import 'package:imaxxtv/screens/payments/billing_screen.dart';
import 'package:imaxxtv/screens/payments/paywall_sheet.dart';
import 'package:imaxxtv/screens/payments/plans_screen.dart';
import 'package:imaxxtv/screens/payments/subscription_screen.dart';
import 'package:imaxxtv/theme/app_theme.dart';
import 'package:imaxxtv/ui/tv/screens/tv_paywall_screen.dart';
import 'package:imaxxtv/ui/tv/tv_theme.dart';

http.Response _ok(Object? data, [int status = 200]) => http.Response(
  jsonEncode({'success': true, 'data': data}),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);
http.Response _err(int status, String code, [Map<String, dynamic>? details]) => http.Response(
  jsonEncode({
    'success': false,
    'error': {'code': code, 'message': code, 'details': ?details},
  }),
  status,
  headers: {'content-type': 'application/json'},
);

Map<String, dynamic> _plan(String id, String name, num price) => {
  'id': id,
  'name': name,
  'period': 'monthly',
  'price': price,
  'originalPrice': null,
  'maxScreens': 1,
  'maxQuality': '720p',
  'downloadsAllowed': true,
  'maxDownloads': 10,
  'hasAds': false,
  'features': <String>[],
};
final _basic = _plan('basic', 'Basic', 99), _premium = _plan('premium', 'Premium', 199);

Map<String, dynamic> _entitled({Object? plan, String source = 'razorpay', bool autoRenew = true, Object? upcoming}) => {
  'subscription': plan == null
      ? null
      : {
          'plan': plan,
          'startsAt': '2026-12-20T10:00:00.000Z',
          'endsAt': '2027-01-20T10:00:00.000Z',
          'source': source,
          'autoRenew': autoRenew,
        },
  'upcoming': upcoming,
  'rentals': <Object>[],
  'purchases': <Object>[],
};

const _checkoutOptions = {
  'key': 'rzp_test_x',
  'currency': 'INR',
  'name': 'IMAXX TV',
  'notes': {'paymentId': 'pay-1'},
};

Map<String, dynamic> _subscriptionCheckout() => {
  'paymentId': 'pay-1',
  'status': 'pending',
  'amount': 99,
  'breakdown': {'listPrice': 99, 'discount': 0, 'tax': 15.1, 'total': 99, 'gstRate': 18, 'pricesIncludeGst': true},
  'autoRenew': true,
  'trialDays': 0,
  'nextChargeAt': '2027-01-20T10:00:00.000Z',
  'renewalAmount': 99,
  'checkout': {..._checkoutOptions, 'subscription_id': 'sub_1'},
};

class _FakeGateway implements PaymentGateway {
  final opened = <Map<String, dynamic>>[];
  Object? fail;

  @override
  Future<GatewayReceipt> pay(Map<String, dynamic> options) async {
    opened.add(options);
    if (fail != null) throw fail!;
    return RazorpayGateway.receiptFrom({'razorpay_payment_id': 'rp_1', 'razorpay_signature': 'sig'}, options)!;
  }
}

void main() {
  late List<String> calls;
  late List<dynamic> bodies;
  late Map<String, http.Response Function()> routes;
  late _FakeGateway gateway;

  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    FlutterSecureStorage.setMockInitialValues({'auth.accessToken': 'tok', 'auth.refreshToken': 'r' * 20});
    calls = [];
    bodies = [];
    routes = {};
    gateway = _FakeGateway();
    final client = MockClient((req) async {
      final path = req.url.path.replaceFirst('/api/v1', '');
      calls.add('${req.method} $path${req.url.hasQuery ? '?${req.url.query}' : ''}');
      bodies.add(req.body.isEmpty ? null : jsonDecode(req.body));
      return (routes['${req.method} $path'] ?? () => _err(404, 'NOT_FOUND'))();
    });
    final tokens = TokenStore();
    session = Session(
      tokens: tokens,
      api: ApiClient(tokens, client: client),
    );
    billing = Billing(gateway: gateway, retryDelay: Duration.zero);
  });

  dynamic bodyOf(String call) => bodies[calls.lastIndexOf(call)];

  // ---------------------------------------------------------------- core

  test('rupees use Indian grouping', () {
    expect([99, 1499, 123456, 15.1, 0].map(rupees), ['₹99', '₹1,499', '₹1,23,456', '₹15.10', '₹0']);
  });

  test('checkout → Razorpay gets `checkout` unchanged → verify → entitlements', () async {
    routes['POST /checkout/subscription'] = () => _ok(_subscriptionCheckout(), 201);
    routes['POST /checkout/verify'] = () => _ok({});
    routes['GET /me/entitlements'] = () => _ok(_entitled(plan: _basic));
    final c = await billing.api.buyPlan('basic', couponCode: 'NEW');
    expect(bodyOf('POST /checkout/subscription'), {'planId': 'basic', 'couponCode': 'NEW', 'autoRenew': true});
    expect(c.summary(PlanPeriod.monthly), startsWith('₹99 today, then ₹99 every month from 20 Jan'));
    expect(await billing.complete(c), PaymentOutcome.done);
    expect(gateway.opened.single, _subscriptionCheckout()['checkout']);
    expect(bodyOf('POST /checkout/verify'), {
      'paymentId': 'pay-1',
      'razorpayPaymentId': 'rp_1',
      'razorpaySubscriptionId': 'sub_1',
      'razorpaySignature': 'sig',
    });
    expect(billing.subscription!.plan.name, 'Basic');
  });

  test('one-time payments verify with the order id; granted ones skip Razorpay', () async {
    routes['POST /checkout/rent'] = () => _ok({
      'paymentId': 'pay-2',
      'status': 'pending',
      'amount': 49,
      'checkout': {..._checkoutOptions, 'order_id': 'order_1', 'amount': 4900},
    }, 201);
    routes['POST /checkout/buy'] = () => _ok({'paymentId': 'pay-3', 'status': 'granted', 'amount': 0}, 201);
    routes['POST /checkout/verify'] = () => _ok({});
    routes['GET /me/entitlements'] = () => _ok(_entitled());
    await billing.complete(await billing.api.rent('t1'));
    expect(bodyOf('POST /checkout/rent'), {'titleId': 't1'});
    expect(bodyOf('POST /checkout/verify')['razorpayOrderId'], 'order_1');
    expect(bodyOf('POST /checkout/verify'), isNot(contains('razorpaySubscriptionId')));
    expect(await billing.complete(await billing.api.buy('t1')), PaymentOutcome.done);
    expect(gateway.opened, hasLength(1));
    expect(calls.where((c) => c == 'POST /checkout/verify'), hasLength(1));
  });

  test('verify is retried when the server is down, then left to the webhook', () async {
    routes['POST /checkout/subscription'] = () => _ok(_subscriptionCheckout(), 201);
    routes['POST /checkout/verify'] = () => _err(502, 'PAYMENT_PROVIDER_ERROR');
    routes['GET /me/entitlements'] = () => _ok(_entitled());
    expect(await billing.complete(await billing.api.buyPlan('basic')), PaymentOutcome.confirming);
    expect(calls.where((c) => c == 'POST /checkout/verify'), hasLength(3));
  });

  test('a rejected signature is reported, and entitlements refreshed anyway', () async {
    routes['POST /checkout/subscription'] = () => _ok(_subscriptionCheckout(), 201);
    routes['POST /checkout/verify'] = () => _err(400, 'INVALID_PAYMENT_SIGNATURE');
    routes['GET /me/entitlements'] = () => _ok(_entitled(plan: _basic));
    final c = await billing.api.buyPlan('basic');
    await expectLater(billing.complete(c), throwsA(isA<ApiException>()));
    expect(calls.last, 'GET /me/entitlements');
    expect(billing.subscription, isNotNull);
  });

  test('answers of an older payment are ignored', () {
    const options = {'order_id': 'order_2'};
    expect(RazorpayGateway.isFor({'razorpay_order_id': 'order_1'}, options), isFalse);
    expect(RazorpayGateway.isFor({'razorpay_order_id': 'order_2'}, options), isTrue);
    expect(RazorpayGateway.isFor({'code': 2}, options), isTrue);
  });

  test('plan buttons follow the subscription source, auto-renewal and a waiting downgrade', () async {
    final basic = Plan.fromJson(_basic), premium = Plan.fromJson(_premium);
    Future<List<PlanAction>> actions(Map<String, dynamic> e) async {
      routes['GET /me/entitlements'] = () => _ok(e);
      await billing.refresh();
      return [billing.actionFor(basic), billing.actionFor(premium)];
    }

    expect(await actions(_entitled()), [PlanAction.buy, PlanAction.buy]);
    expect(await actions(_entitled(plan: _basic)), [PlanAction.current, PlanAction.change]);
    expect(await actions(_entitled(plan: _basic, source: 'trial')), [PlanAction.current, PlanAction.change]);
    expect(await actions(_entitled(plan: _basic, autoRenew: false)), [PlanAction.extend, PlanAction.change]);
    expect(await actions(_entitled(plan: _basic, source: 'admin')), [PlanAction.current, PlanAction.contactSupport]);
    final waiting = {'plan': _basic, 'startsAt': '2027-01-20T10:00:00.000Z', 'autoRenew': true};
    expect(await actions(_entitled(plan: _premium, autoRenew: false, upcoming: waiting)), [
      PlanAction.scheduled,
      PlanAction.current,
    ]);
    expect(billing.upcoming!.line, startsWith('Basic starts on 20 Jan'));
  });

  test('every documented error has its own text', () {
    String? text(String code, [Map<String, dynamic>? d]) => paymentError(ApiException(code, 'raw', details: d));
    for (final r in [
      'not_found',
      'not_started',
      'expired',
      'wrong_plan',
      'used_up',
      'already_used',
      'not_first_time',
    ]) {
      expect(text('COUPON_INVALID', {'reason': r}), isNot('This coupon can\'t be used.'), reason: r);
    }
    for (final c in [
      'NOT_FOR_SALE', 'ALREADY_RENTED', 'ALREADY_OWNED', 'SUBSCRIPTION_ACTIVE', 'AUTOPAY_ACTIVE', //
      'INVALID_PAYMENT_SIGNATURE', 'PAYMENT_MISMATCH', 'PAYMENT_NOT_COMPLETED', 'PAYMENT_PROVIDER_ERROR',
      'PAYMENTS_NOT_CONFIGURED', 'NO_SUBSCRIPTION', 'PLAN_CHANGE_NOT_AVAILABLE', 'CHANGE_ALREADY_SCHEDULED',
      'SAME_PLAN',
    ]) {
      expect(text(c), isNotNull, reason: c);
    }
    expect(text('OTP_INVALID'), isNull);
  });

  test('invoice downloads bytes, refreshes an expired token, and reports JSON errors', () async {
    var expired = true;
    routes['POST /auth/refresh'] = () {
      expired = false;
      return _ok({'accessToken': 'new', 'refreshToken': 'n' * 20});
    };
    routes['GET /me/billing/b1/invoice'] = () => expired
        ? _err(401, 'TOKEN_EXPIRED')
        : http.Response.bytes([37, 80, 68, 70], 200, headers: {'content-type': 'application/pdf'});
    expect(await billing.api.invoice('b1'), [37, 80, 68, 70]);
    routes['GET /me/billing/b2/invoice'] = () => _err(404, 'INVOICE_NOT_FOUND');
    await expectLater(billing.api.invoice('b2'), throwsA(isA<ApiException>()));
  });

  test('autopay: null when there is none; cancel sends {}', () async {
    routes['GET /me/autopay'] = () => _ok(null);
    expect(await billing.api.autopay(), isNull);
    routes['POST /me/autopay/cancel'] = () => _ok({});
    routes['GET /me/entitlements'] = () => _ok(_entitled());
    await billing.cancelAutopay();
    expect(bodyOf('POST /me/autopay/cancel'), <String, dynamic>{});
  });

  test('signing out forgets the plan, even with an answer on its way', () async {
    routes['GET /me/entitlements'] = () => _ok(_entitled(plan: _basic));
    final late = billing.refresh();
    billing.clear();
    await late;
    expect(billing.entitlements, isNull);
  });

  // ---------------------------------------------------------------- phone

  Future<void> frames(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> show(WidgetTester tester, Widget Function(BuildContext) child) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(body: Builder(builder: child)),
      ),
    );
    await frames(tester);
  }

  final title = mediaFromCard(
    TitleCard.fromJson({'id': 't1', 'type': 'movie', 'title': 'Steel City', 'slug': 'steel-city'}),
  );
  ApiException paywall([Map<String, dynamic>? options]) => ApiException(
    'PAYMENT_REQUIRED',
    'Subscribe to watch',
    status: 402,
    details: {
      'options':
          options ??
          {
            'subscription': true,
            'rent': {'price': 49, 'windowHours': 48},
            'buy': {'price': 149},
          },
    },
  );

  testWidgets('paywall → rent → breakdown → cancelled → paid → unlocked', (tester) async {
    routes['POST /checkout/rent'] = () => _ok({
      'paymentId': 'pay-2',
      'status': 'pending',
      'amount': 49,
      'breakdown': {'listPrice': 49, 'discount': 0, 'tax': 7.47, 'total': 49, 'gstRate': 18, 'pricesIncludeGst': true},
      'checkout': {..._checkoutOptions, 'order_id': 'order_1'},
    }, 201);
    routes['POST /checkout/verify'] = () => _ok({});
    routes['GET /me/entitlements'] = () => _ok(_entitled());
    bool? unlocked;
    await show(
      tester,
      (c) =>
          TextButton(onPressed: () async => unlocked = await showPaywall(c, title, paywall()), child: const Text('go')),
    );
    await tester.tap(find.text('go'));
    await frames(tester);
    expect(find.text('See plans'), findsOneWidget);
    expect(find.text('Buy for ₹149'), findsOneWidget);
    await tester.tap(find.text('Rent for ₹49 · 48 h'));
    await frames(tester);
    expect(find.text('Includes GST (18%)'), findsOneWidget);

    gateway.fail = const GatewayException('Payment cancelled', cancelled: true);
    await tester.tap(find.text('Pay ₹49'));
    await frames(tester);
    expect(find.text('Payment cancelled'), findsOneWidget);
    expect(unlocked, isNull);

    gateway.fail = null;
    await tester.tap(find.text('Pay ₹49'));
    await frames(tester);
    expect(unlocked, isTrue);
    expect(calls.where((c) => c == 'POST /checkout/rent'), hasLength(1));
  });

  testWidgets('store builds never offer to buy', (tester) async {
    billing = Billing(gateway: gateway, canPay: false);
    routes['GET /me/entitlements'] = () => _ok(_entitled(plan: _basic));
    routes['GET /me/autopay'] = () => _ok(null);
    await show(tester, (c) => TextButton(onPressed: () => showPaywall(c, title, paywall()), child: const Text('go')));
    await tester.tap(find.text('go'));
    await frames(tester);
    expect(find.text('This title isn\'t included in your plan.'), findsOneWidget);
    expect(find.textContaining('₹'), findsNothing);
    expect(find.text('See plans'), findsNothing);

    await show(tester, (_) => const SubscriptionScreen());
    expect(find.text('Change plan'), findsNothing);
    expect(find.text('Cancel auto-renewal'), findsOneWidget);
  });

  testWidgets('plan purchase with a coupon: rejected, then applied and sent', (tester) async {
    routes['GET /plans'] = () => _ok([_basic, _premium]);
    routes['GET /me/entitlements'] = () => _ok(_entitled());
    routes['POST /coupons/validate'] = () => _err(400, 'COUPON_INVALID', {'reason': 'expired'});
    routes['POST /checkout/subscription'] = () => _ok(_subscriptionCheckout(), 201);
    routes['POST /checkout/verify'] = () => _ok({});
    await show(tester, (_) => const PlansScreen());
    await tester.tap(find.text('Buy').first);
    await frames(tester);
    await tester.enterText(find.byType(TextField), 'testtrial7');
    await tester.tap(find.text('Apply'));
    await frames(tester);
    expect(find.text('This coupon has expired.'), findsOneWidget);

    routes['POST /coupons/validate'] = () => _ok({'code': 'TESTTRIAL7', 'type': 'free_trial', 'trialDays': 7});
    await tester.tap(find.text('Apply'));
    await frames(tester);
    expect(find.text('TESTTRIAL7 applied: 7 days free'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await frames(tester);
    expect(bodyOf('POST /checkout/subscription'), {'planId': 'basic', 'couponCode': 'TESTTRIAL7', 'autoRenew': true});
    expect(find.textContaining('then ₹99 every month'), findsOneWidget);
    await tester.tap(find.text('Pay ₹99'));
    await frames(tester);
    expect(calls, contains('POST /checkout/verify'));
  });

  testWidgets('downgrade: preview, ₹0 mandate, then "starts on"', (tester) async {
    var changed = false;
    final waiting = {'plan': _basic, 'startsAt': '2027-01-20T10:00:00.000Z', 'autoRenew': true};
    routes['GET /plans'] = () => _ok([_basic, _premium]);
    routes['GET /me/entitlements'] = () =>
        _ok(_entitled(plan: _premium, autoRenew: !changed, upcoming: changed ? waiting : null));
    final preview = {
      'type': 'downgrade',
      'credit': 0,
      'chargeNow': 0,
      'effectiveAt': '2027-01-20T10:00:00.000Z',
      'autoRenew': true,
      'newPlanUntil': null,
      'nextChargeAt': '2027-01-20T10:00:00.000Z',
      'renewalAmount': 99,
      'message': 'You keep Premium until 20 Jan 2027.',
    };
    routes['GET /subscriptions/change/preview'] = () => _ok(preview);
    routes['POST /subscriptions/change'] = () => _ok({..._subscriptionCheckout(), 'amount': 0, 'change': preview}, 201);
    routes['POST /checkout/verify'] = () {
      changed = true;
      return _ok({});
    };
    await show(tester, (c) => TextButton(onPressed: () => PlansScreen.open(c), child: const Text('go')));
    await tester.tap(find.text('go'));
    await frames(tester);
    await tester.tap(find.text('Change plan'));
    await frames(tester);
    expect(calls.last, 'GET /subscriptions/change/preview?planId=basic&autoRenew=true');
    expect(find.text('You keep Premium until 20 Jan 2027.'), findsOneWidget);
    await tester.tap(find.text('Approve auto-pay'));
    await frames(tester);
    expect(bodyOf('POST /subscriptions/change'), {'planId': 'basic', 'autoRenew': true});
    expect(gateway.opened, hasLength(1));
    expect(find.textContaining('Basic starts on 20 Jan'), findsOneWidget);
    expect(find.byType(PlansScreen), findsNothing);
  });

  testWidgets('my plan: cancel auto-renewal, rentals; support plans can\'t be changed', (tester) async {
    var cancelled = false;
    routes['GET /me/entitlements'] = () => _ok({
      ..._entitled(plan: _basic, autoRenew: !cancelled),
      'rentals': [
        {
          'title': {'id': 't1', 'type': 'movie', 'title': 'Steel City', 'slug': 'steel-city'},
          'rentedAt': '2026-12-20T10:00:00.000Z',
          'expiresAt': DateTime.now().add(const Duration(hours: 20, minutes: 5)).toUtc().toIso8601String(),
        },
      ],
    });
    routes['GET /me/autopay'] = () => _ok(
      cancelled
          ? null
          : {
              'plan': {'name': 'Basic'},
              'status': 'active',
              'renews': true,
              'nextChargeAt': '2027-01-20T10:00:00.000Z',
              'renewalAmount': 99,
              'accessUntil': '2027-01-21T10:00:00.000Z',
            },
    );
    routes['POST /me/autopay/cancel'] = () {
      cancelled = true;
      return _ok({});
    };
    await show(tester, (_) => const SubscriptionScreen());
    expect(find.text('Renews on 20 Jan 2027 for ₹99'), findsOneWidget);
    expect(find.text('Expires in 20 h'), findsOneWidget);
    await tester.tap(find.text('Cancel auto-renewal'));
    await frames(tester);
    await tester.tap(find.text('Cancel auto-renewal').last);
    await frames(tester);
    expect(find.text('Watch until 20 Jan 2027'), findsOneWidget);
    expect(find.text('Cancel auto-renewal'), findsNothing);

    routes['GET /me/entitlements'] = () => _ok(_entitled(plan: _basic, source: 'admin'));
    await tester.pumpWidget(const SizedBox());
    await show(tester, (_) => const SubscriptionScreen());
    expect(find.text('Change plan'), findsNothing);
    expect(find.textContaining('Contact support'), findsOneWidget);
  });

  testWidgets('payment history: purposes, statuses, refunds, invoices', (tester) async {
    Map<String, dynamic> row(String id, Map<String, dynamic> more) => {
      'id': id,
      'item': 'Basic',
      'kind': 'subscription',
      'purpose': 'new',
      'status': 'paid',
      'amount': 99,
      'tax': 15.1,
      'discount': 0,
      'refunded': 0,
      'method': 'upi',
      'invoiceNumber': null,
      'hasInvoice': false,
      'failureReason': null,
      'paidAt': '2026-12-20T10:00:00.000Z',
      ...more,
    };
    routes['GET /me/billing'] = () => _ok({
      'items': [
        row('1', {'purpose': 'upgrade', 'invoiceNumber': 'IMX/2026-27/000042', 'hasInvoice': true}),
        row('2', {'purpose': 'renewal', 'status': 'failed', 'failureReason': 'Bank declined'}),
        row('3', {'status': 'partially_refunded', 'refunded': 50}),
        row('4', {'purpose': 'trial', 'amount': 0, 'tax': 0}),
      ],
      'page': 1,
      'limit': 20,
      'total': 4,
    });
    await show(tester, (_) => const BillingScreen());
    expect(calls, ['GET /me/billing?page=1&limit=20']);
    expect(find.text('Basic · Upgrade'), findsOneWidget);
    expect(find.text('Invoice IMX/2026-27/000042'), findsOneWidget);
    expect(find.text('Bank declined'), findsOneWidget);
    expect(find.textContaining('₹50 refunded'), findsOneWidget);
    expect(find.text('Basic · Free trial'), findsOneWidget);
  });

  // ---------------------------------------------------------------- big screen

  testWidgets('TV paywall: QR code, no payment, closes itself once something was bought', (tester) async {
    var bought = false;
    routes['GET /me/entitlements'] = () => _ok(_entitled(plan: bought ? _basic : null));
    routes['POST /auth/device/code'] = () => _ok({
      'deviceCode': 'd',
      'userCode': 'K7QM-3XPA',
      'verificationUrl': 'https://imaxx.example/activate',
      'verificationUrlComplete': 'https://imaxx.example/activate?code=K7QM3XPA',
      'expiresIn': 600,
      'interval': 5,
    });
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    bool? unlocked;
    await tester.pumpWidget(
      MaterialApp(
        builder: (_, child) => TvCanvas(child: child!),
        home: Builder(
          builder: (c) => TextButton(
            autofocus: true,
            onPressed: () async => unlocked = await Navigator.of(c).push(TvPaywallScreen.route(title, paywall())),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await frames(tester);
    expect(find.text('Scan to subscribe'), findsNWidgets(2)); // heading + under the code
    expect(find.text('Subscribe, rent for ₹49 (48 h) or buy for ₹149 to watch Steel City.'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.select); // "I've paid, check now"
    await frames(tester);
    expect(find.textContaining('Nothing new yet'), findsOneWidget);
    expect(unlocked, isNull);

    bought = true;
    await tester.pump(const Duration(seconds: 10));
    await frames(tester);
    expect(unlocked, isTrue);
    expect(gateway.opened, isEmpty);
    expect(calls.where((c) => c.contains('/checkout')), isEmpty);
  });
}
