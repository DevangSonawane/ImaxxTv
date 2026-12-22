// Paying from a TV by QR code (TV_QR_PAYMENTS_API.md): the television and the phone side.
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
import 'package:imaxxtv/core/links/app_link.dart';
import 'package:imaxxtv/core/links/incoming_links.dart';
import 'package:imaxxtv/core/payments/billing.dart';
import 'package:imaxxtv/core/payments/payment_gateway.dart';
import 'package:imaxxtv/core/payments/qr_checkout.dart';
import 'package:imaxxtv/core/payments/tv_payment.dart';
import 'package:imaxxtv/screens/payments/tv_payment_screen.dart';
import 'package:imaxxtv/theme/app_theme.dart';
import 'package:imaxxtv/ui/tv/screens/tv_pay_screen.dart';
import 'package:imaxxtv/ui/tv/screens/tv_paywall_screen.dart';
import 'package:imaxxtv/ui/tv/tv_theme.dart';

http.Response _ok(Object? data) => http.Response(
  jsonEncode({'success': true, 'data': data}),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);
http.Response _err(int status, String code) => http.Response(
  jsonEncode({
    'success': false,
    'error': {'code': code, 'message': code},
  }),
  status,
  headers: {'content-type': 'application/json'},
);

Map<String, dynamic> _plan(String id, String name, num price) => {
  'id': id,
  'name': name,
  'period': 'monthly',
  'price': price,
};
final _basic = _plan('basic', 'Basic', 99), _premium = _plan('premium', 'Premium', 199);
const _film = {'id': 't1', 'slug': 'steel-city', 'title': 'Steel City', 'price': 49, 'rentHours': 48};

Map<String, dynamic> _entitled([Object? plan]) => {
  'subscription': plan == null ? null : {'plan': plan, 'source': 'razorpay', 'autoRenew': true},
  'upcoming': null,
  'rentals': <Object>[],
  'purchases': <Object>[],
};

class _Gateway implements PaymentGateway {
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
  late List<http.Request> requests;
  late Map<String, http.Response Function()> routes;
  late _Gateway gateway;
  late int codes;
  late String host;
  late Map<String, dynamic> item;
  var status = 'pending';

  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    FlutterSecureStorage.setMockInitialValues({'auth.accessToken': 'tok', 'auth.refreshToken': 'r' * 20});
    calls = [];
    requests = [];
    codes = 0;
    status = 'pending';
    host = 'https://imaxx.example';
    item = {'kind': 'rent', 'plan': null, 'title': _film};
    gateway = _Gateway();
    routes = {
      'POST /checkout/qr': () {
        codes++;
        status = 'pending';
        return _ok({
          'code': 'K7QM-3XP$codes',
          'payUrl': '$host/pay',
          'payUrlComplete': '$host/pay?code=K7QM3XP$codes',
          'expiresIn': 900,
          'interval': 3,
          'item': item,
        });
      },
      'GET /me/entitlements': () => _ok(_entitled()),
    };
    final client = MockClient((req) async {
      final path = req.url.path.replaceFirst('/api/v1', '');
      calls.add('${req.method} $path');
      requests.add(req);
      final fixed = routes['${req.method} $path'];
      if (fixed != null) return fixed();
      if (path.startsWith('/checkout/qr/')) {
        return _ok(req.method == 'DELETE' ? {'cancelled': true} : {'status': status});
      }
      return _err(404, 'NOT_FOUND');
    });
    final tokens = TokenStore();
    session = Session(
      tokens: tokens,
      api: ApiClient(tokens, client: client),
    );
    billing = Billing(gateway: gateway, retryDelay: Duration.zero);
  });

  int count(String call) => calls.where((c) => c == call).length;
  Map<String, dynamic> bodyOf(String call) =>
      jsonDecode(requests[calls.lastIndexOf(call)].body) as Map<String, dynamic>;

  Future<void> frames(WidgetTester t, [int n = 12]) async {
    for (var i = 0; i < n; i++) {
      await t.pump(const Duration(milliseconds: 60));
    }
  }

  // ---------------------------------------------------------------- models and links

  test('what is being paid for, in one line', () {
    String line(Map<String, dynamic> j) => PayItem.fromJson(j).line;
    expect(line({'kind': 'rent', 'title': _film}), 'Rent Steel City for ₹49 · 48 hours');
    expect(
      line({
        'kind': 'buy',
        'title': {..._film, 'price': 149},
      }),
      'Buy Steel City for ₹149',
    );
    expect(line({'kind': 'subscription', 'plan': _basic}), 'Basic plan · ₹99 / month');
    expect(line({'kind': 'subscription'}), 'Choose a plan on your phone');
    expect(line({'kind': 'change', 'plan': _premium}), 'Change to Premium · ₹199 / month');
  });

  test('the request carries only what the kind needs', () {
    expect(const PayOrder.rent('t1').toJson(), {'kind': 'rent', 'titleId': 't1'});
    expect(const PayOrder.plan().toJson(), {'kind': 'subscription'});
    expect(const PayOrder.plan(planId: 'p', couponCode: 'NEW').toJson(), {
      'kind': 'subscription',
      'planId': 'p',
      'couponCode': 'NEW',
    });
    expect(const PayOrder.change(planId: 'p').toJson(), {'kind': 'change', 'planId': 'p'});
  });

  test('/pay links open without a sign-in', () {
    expect((AppLink.fromUri(Uri.parse('https://x.test/pay?code=K7QM3XPA')) as PayLink).code, 'K7QM3XPA');
    expect((AppLink.fromUri(Uri.parse('imaxxtv://pay')) as PayLink).code, isNull);
    final links = IncomingLinks()..add(const PayLink('K7QM3XPA'));
    expect(session.stage, SessionStage.loading);
    expect(links.take(), isNull); // still starting up
  });

  test('codes are accepted with or without the dash, in any case', () {
    expect(TvPayment.clean('k7qm-3xpa'), 'K7QM3XPA');
    expect(TvPayment.clean(' K7QM3XPA '), 'K7QM3XPA');
    expect(TvPayment.clean('K7QM'), isNull);
  });

  // ---------------------------------------------------------------- television: polling

  testWidgets('polls through opened and paying to paid, then refreshes the entitlements', (tester) async {
    final pay = QrCheckout(billing, const PayOrder.rent('t1'));
    await tester.pump();
    expect(bodyOf('POST /checkout/qr'), {'kind': 'rent', 'titleId': 't1'});
    expect(pay.code!.code, 'K7QM-3XP1');
    for (final s in ['opened', 'paying']) {
      status = s;
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();
      expect(pay.status.name, s);
      expect(pay.done, isFalse);
    }
    status = 'paid';
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(pay.done, isTrue);
    expect(calls.last, 'GET /me/entitlements');
    pay.dispose();
    await tester.pump(const Duration(seconds: 10));
    expect(calls.where((c) => c.startsWith('DELETE')), isEmpty); // paid codes aren't cancelled
    expect(count('GET /checkout/qr/K7QM-3XP1'), 3);
  });

  testWidgets('replaces a code that ran out, and one about to run out if nobody scanned it', (tester) async {
    var now = DateTime(2026, 12, 22);
    final pay = QrCheckout(billing, const PayOrder.plan(), now: () => now);
    await tester.pump();
    status = 'expired';
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(pay.code!.code, 'K7QM-3XP2');

    now = now.add(const Duration(seconds: 880));
    status = 'opened'; // someone is on the page: leave the code alone
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(codes, 2);
    status = 'pending';
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(pay.code!.code, 'K7QM-3XP3');
    expect(calls, contains('DELETE /checkout/qr/K7QM-3XP2'));
    pay.dispose();
    await tester.pump();
    expect(calls.last, 'DELETE /checkout/qr/K7QM-3XP3');
  });

  testWidgets('a bad connection keeps the code; an unknown code gets a new one', (tester) async {
    final pay = QrCheckout(billing, const PayOrder.plan());
    await tester.pump();
    routes['GET /checkout/qr/K7QM-3XP1'] = () => _err(503, 'DOWN');
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect((pay.code!.code, pay.error), ('K7QM-3XP1', null));
    routes['GET /checkout/qr/K7QM-3XP1'] = () => _err(404, 'PAY_CODE_INVALID');
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(pay.code!.code, 'K7QM-3XP2');
    pay.dispose();
    await tester.pump();
  });

  // ---------------------------------------------------------------- television: screens

  final title = mediaFromCard(
    TitleCard.fromJson({'id': 't1', 'type': 'movie', 'title': 'Steel City', 'slug': 'steel-city'}),
  );
  final wall = ApiException(
    'PAYMENT_REQUIRED',
    'Subscribe to watch',
    status: 402,
    details: {
      'options': {
        'subscription': true,
        'rent': {'price': 49, 'windowHours': 48},
        'buy': {'price': 149},
      },
    },
  );

  Future<List<bool?>> openTv(WidgetTester tester, Route<bool> Function() route) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final result = <bool?>[];
    await tester.pumpWidget(const SizedBox()); // closes what an earlier call opened
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        builder: (_, child) => TvCanvas(child: child!),
        home: Builder(
          builder: (c) => TextButton(
            onPressed: () async => result.add(await Navigator.of(c).push(route())),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await frames(tester);
    return result;
  }

  testWidgets('paywall → rent with the remote → QR → paid → unlocked', (tester) async {
    final result = await openTv(tester, () => TvPaywallScreen.route(title, wall));
    expect(find.text('Subscribe, rent for ₹49 (48 h) or buy for ₹149 to watch Steel City.'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await frames(tester);
    expect(bodyOf('POST /checkout/qr'), {'kind': 'rent', 'titleId': 't1'});
    expect(find.text('Rent Steel City for ₹49 · 48 hours'), findsOneWidget);
    expect(find.text('K7QM-3XP1'), findsOneWidget);
    expect(find.textContaining('open imaxx.example/pay'), findsOneWidget);
    expect(find.text('Scan to pay'), findsOneWidget);
    expect(find.text('Scan with your phone to pay'), findsOneWidget);

    status = 'paying';
    await tester.pump(const Duration(seconds: 3));
    await frames(tester, 2);
    expect(find.text('Waiting for payment…'), findsOneWidget);
    status = 'paid';
    await tester.pump(const Duration(seconds: 3));
    await frames(tester, 2);
    expect(find.text('Payment received ✔'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await frames(tester);
    expect(result, [true]);
    expect(gateway.opened, isEmpty); // never Razorpay on a TV
  });

  testWidgets('cancel returns to the paywall and cancels the code; a purchase elsewhere unlocks', (tester) async {
    host = 'http://localhost:3000';
    final result = await openTv(tester, () => TvPaywallScreen.route(title, wall));
    await tester.sendKeyEvent(LogicalKeyboardKey.select); // Subscribe
    await frames(tester);
    expect(bodyOf('POST /checkout/qr'), {'kind': 'subscription'});
    // No public page yet: the phone app instead, and no useless QR code.
    expect(find.textContaining('Pay for a TV'), findsOneWidget);
    expect(find.text('Scan to pay'), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.select); // Cancel
    await frames(tester);
    expect(calls, contains('DELETE /checkout/qr/K7QM-3XP1'));
    expect(find.text('Watch Steel City'), findsOneWidget);
    routes['GET /me/entitlements'] = () => _ok(_entitled(_basic));
    await tester.pump(const Duration(seconds: 10));
    await frames(tester);
    expect(result, [true]);
  });

  testWidgets('plans: buying without a plan, changing with one', (tester) async {
    routes['GET /plans'] = () => _ok([_basic, _premium]);
    await openTv(tester, TvPlansScreen.route);
    expect(find.text('Choose a plan'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await frames(tester);
    expect(bodyOf('POST /checkout/qr'), {'kind': 'subscription', 'planId': 'basic'});
    await tester.sendKeyEvent(LogicalKeyboardKey.select); // Cancel
    await frames(tester);

    routes['GET /me/entitlements'] = () => _ok(_entitled(_basic));
    await billing.refresh();
    await frames(tester);
    await openTv(tester, TvPlansScreen.route);
    expect(find.text('Change plan'), findsOneWidget);
    expect(find.textContaining('Your plan'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await frames(tester);
    expect(bodyOf('POST /checkout/qr'), {'kind': 'change', 'planId': 'premium'});
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await frames(tester);
  });

  testWidgets('no code: the reason and Try again', (tester) async {
    final create = routes['POST /checkout/qr']!;
    routes['POST /checkout/qr'] = () => _err(400, 'NOT_FOR_SALE');
    await openTv(tester, () => TvPayScreen.route(const PayOrder.buy('t1')));
    expect(find.text('This title can\'t be rented or bought.'), findsOneWidget);
    routes['POST /checkout/qr'] = create;
    await tester.tap(find.text('Try again'));
    await frames(tester);
    expect(find.text('K7QM-3XP1'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await frames(tester);
  });

  // ---------------------------------------------------------------- phone

  Map<String, dynamic> request([Map<String, dynamic> more = const {}]) => {
    'code': 'K7QM-3XPA',
    'status': 'opened',
    'account': {'name': 'Anil', 'email': 'an***@gmail.com', 'phone': null},
    'kind': 'subscription',
    'plan': null,
    'title': null,
    'currentPlan': null,
    'couponCode': null,
    'choosePlan': false,
    'expiresIn': 812,
    ...more,
  };
  Map<String, dynamic> checkout([String state = 'pending']) => {
    'paymentId': 'pay-1',
    'status': state,
    'amount': 99,
    'autoRenew': true,
    'checkout': {'key': 'rzp_test_x', 'subscription_id': 'sub_1'},
  };

  Future<void> openPhone(WidgetTester tester, String? code) async {
    tester.view.physicalSize = const Size(1170, 3600);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: TvPaymentScreen(code: code),
      ),
    );
    await frames(tester);
  }

  testWidgets('phone: choose a plan, coupon, coins → Razorpay → verify, all without a token', (tester) async {
    routes['GET /pay/K7QM3XPA'] = () => _ok(request({'choosePlan': true}));
    routes['GET /plans'] = () => _ok([_basic, _premium]);
    routes['POST /pay/K7QM3XPA/checkout'] = () => _ok(checkout());
    routes['POST /pay/K7QM3XPA/verify'] = () => _ok({'status': 'paid'});
    await openPhone(tester, 'k7qm-3xpa');
    expect(find.text('Paying for an***@gmail.com'), findsOneWidget);
    await tester.tap(find.text('Choose a plan').last); // the button: nothing chosen yet
    await frames(tester);
    expect(count('POST /pay/K7QM3XPA/checkout'), 0);

    await tester.tap(find.text('Premium'));
    await frames(tester);
    await tester.enterText(find.byType(TextField), 'diwali50');
    await tester.tap(find.byType(Switch).last); // coins
    await frames(tester);
    gateway.fail = const GatewayException('Payment cancelled', cancelled: true);
    await tester.tap(find.text('Continue with Premium'));
    await frames(tester);
    expect(find.text('Payment cancelled'), findsOneWidget);
    expect(bodyOf('POST /pay/K7QM3XPA/checkout'), {
      'planId': 'premium',
      'autoRenew': true,
      'couponCode': 'DIWALI50',
      'useCoins': true,
    });

    gateway.fail = null;
    await tester.tap(find.text('Continue with Premium'));
    await frames(tester);
    expect(gateway.opened.last, checkout()['checkout']); // unchanged
    expect(bodyOf('POST /pay/K7QM3XPA/verify'), {
      'paymentId': 'pay-1',
      'razorpayPaymentId': 'rp_1',
      'razorpaySubscriptionId': 'sub_1',
      'razorpaySignature': 'sig',
    });
    expect(find.text(TvPayment.doneMessage), findsOneWidget);
    expect(requests.where((r) => r.headers.containsKey('Authorization')), isEmpty);
  });

  testWidgets('phone: a rental sends no plan options; an expired code goes back to the code box', (tester) async {
    routes['GET /pay/K7QM3XPA'] = () => _ok(request({'kind': 'rent', 'title': _film}));
    routes['POST /pay/K7QM3XPA/checkout'] = () => _err(404, 'PAY_CODE_INVALID');
    await openPhone(tester, null);
    await tester.enterText(find.byType(TextField), 'K7QM-3XPA');
    await tester.tap(find.text('Continue'));
    await frames(tester);
    expect(find.text('Rent Steel City for ₹49 · 48 hours'), findsOneWidget);
    expect(find.text('Renew automatically'), findsNothing);
    await tester.tap(find.text('Pay ₹49'));
    await frames(tester);
    expect(bodyOf('POST /pay/K7QM3XPA/checkout'), isEmpty);
    expect(find.text('This code has expired. Start again on your TV.'), findsOneWidget);
    expect(find.text('Enter the code on your TV'), findsOneWidget);
  });

  test('phone: every answer to a payment', () async {
    Future<TvPayment> run({http.Response Function()? pay, http.Response Function()? verify}) async {
      routes['GET /pay/K7QM3XPA'] = () => _ok(request({'plan': _basic}));
      routes['POST /pay/K7QM3XPA/checkout'] = pay ?? () => _ok(checkout());
      routes['POST /pay/K7QM3XPA/verify'] = verify ?? () => _ok({});
      final p = TvPayment(billing);
      await p.load('K7QM3XPA');
      await p.pay();
      return p;
    }

    expect((await run(pay: () => _ok(checkout('granted')))).finished, TvPayment.doneMessage);
    expect(gateway.opened, isEmpty);
    expect((await run(pay: () => _err(409, 'PAY_CODE_USED'))).finished, contains('Already paid'));
    expect((await run(pay: () => _err(409, 'ALREADY_OWNED'))).finished, contains('already have this title'));
    expect((await run(pay: () => _err(409, 'SUBSCRIPTION_ACTIVE'))).error, contains('Change plan'));
    expect((await run(pay: () => _err(400, 'PAY_ITEM_MISMATCH'))).error, isNotNull);
    expect(calls.last, 'GET /pay/K7QM3XPA'); // loaded again

    // The money has moved: none of these may ask for it a second time.
    expect((await run(verify: () => _err(409, 'PAY_CODE_USED'))).finished, TvPayment.doneMessage);
    expect((await run(verify: () => _err(404, 'PAY_CODE_INVALID'))).finished, TvPayment.confirmingMessage);
    expect((await run(verify: () => _err(503, 'DOWN'))).finished, TvPayment.confirmingMessage);
    final bad = await run(verify: () => _err(400, 'INVALID_PAYMENT_SIGNATURE'));
    expect(bad.finished, contains('could not be verified'));
    expect(bad.unverified, isTrue);
    // Not completed: this one can be tried again.
    final open = await run(verify: () => _err(402, 'PAYMENT_NOT_COMPLETED'));
    expect((open.finished, open.error), (null, 'Payment not completed, try again.'));
  });

  test('phone: paid already, and a plan change hides the plan being replaced', () async {
    routes['GET /pay/K7QM3XPA'] = () => _ok(request({'status': 'paid'}));
    final p = TvPayment(billing);
    await p.load('K7QM3XPA');
    expect(p.finished, 'Already paid. Continue on your TV.');

    routes['GET /pay/K7QM3XPA'] = () => _ok(request({'kind': 'change', 'choosePlan': true, 'currentPlan': _basic}));
    routes['GET /plans'] = () => _ok([_basic, _premium]);
    routes['POST /pay/K7QM3XPA/checkout'] = () => _ok(checkout('granted'));
    final c = TvPayment(billing);
    await c.load('K7QM3XPA');
    expect(c.plans.map((x) => x.id), ['premium']);
    await c.pay(coupon: 'NEW');
    expect(bodyOf('POST /pay/K7QM3XPA/checkout'), {'planId': 'premium', 'autoRenew': true});
  });
}
