import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:imaxxtv/core/account/inbox.dart';
import 'package:imaxxtv/core/account/push.dart';
import 'package:imaxxtv/core/account/rewards.dart';
import 'package:imaxxtv/core/account/support.dart';
import 'package:imaxxtv/core/api/api_client.dart';
import 'package:imaxxtv/core/app/app_status.dart';
import 'package:imaxxtv/core/auth/session.dart';
import 'package:imaxxtv/core/auth/token_store.dart';
import 'package:imaxxtv/core/links/app_link.dart';
import 'package:imaxxtv/core/links/incoming_links.dart';
import 'package:imaxxtv/screens/account/edit_account_screen.dart';
import 'package:imaxxtv/screens/help/help_screen.dart';
import 'package:imaxxtv/screens/help/report_sheet.dart';
import 'package:imaxxtv/screens/help/tickets_screen.dart';
import 'package:imaxxtv/screens/notifications_screen.dart';
import 'package:imaxxtv/screens/rewards_screen.dart';
import 'package:imaxxtv/screens/startup/startup_gate.dart';
import 'package:imaxxtv/theme/app_theme.dart';

http.Response _ok(Object? data) => http.Response(
  jsonEncode({'success': true, 'data': data}),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);
http.Response _err(int status, String code, [String? message]) => http.Response(
  jsonEncode({
    'success': false,
    'error': {'code': code, 'message': message ?? code},
  }),
  status,
  headers: {'content-type': 'application/json'},
);

/// App config, inbox, support, coins and referrals, links, push token, `PATCH /me`.
void main() {
  late List<String> calls;
  late List<dynamic> bodies;
  late Map<String, http.Response Function()> routes;

  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    FlutterSecureStorage.setMockInitialValues({'auth.accessToken': 'tok', 'auth.refreshToken': 'r' * 20});
    calls = [];
    bodies = [];
    routes = {
      'GET /me': () => _ok({
        'id': 'u1',
        'name': 'Rahul',
        'phone': '9876543210',
        'language': 'en',
        'notificationPrefs': {'push': true, 'email': true, 'newReleases': true, 'offers': false},
      }),
      'GET /profiles': () => _ok({'accountHasPin': false, 'profiles': <Object>[]}),
    };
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
    appStatus = AppStatus();
    inbox = Inbox();
  });

  dynamic bodyOf(String call) => bodies[calls.lastIndexOf(call)];

  Future<void> frames(WidgetTester t) async {
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> show(WidgetTester t, Widget home) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.75;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        builder: (_, child) => StartupGate(child: child!),
        home: home,
      ),
    );
    await frames(t);
  }

  Map<String, dynamic> config({bool maintenance = false, Map<String, dynamic>? update}) => {
    'maintenance': {'enabled': maintenance, 'message': 'Back at 3', 'endsAt': null},
    'update':
        update ?? {'required': false, 'available': false, 'latestVersion': null, 'minVersion': null, 'storeUrl': null},
    'support': {'email': 'help@example.com', 'phone': null, 'whatsapp': '+91 98765 43210', 'hours': '9 to 6'},
    'legal': {'termsUrl': null, 'privacyUrl': 'https://example.com/privacy', 'refundUrl': null, 'aboutUrl': null},
    'pages': [
      {'slug': 'terms', 'title': 'Terms of Use'},
    ],
  };

  // ---------------------------------------------------------------- app status

  testWidgets('maintenance covers the app and goes away with Try again', (tester) async {
    routes['GET /app/config'] = () => _ok(config(maintenance: true));
    await show(tester, const Text('home'));
    await appStatus.load();
    await frames(tester);
    expect(find.text('We\'ll be back soon'), findsOneWidget);
    expect(find.text('Back at 3'), findsOneWidget);
    routes['GET /app/config'] = () => _ok(config());
    await tester.tap(find.text('Try again'));
    await frames(tester);
    expect(find.text('We\'ll be back soon'), findsNothing);
    expect(find.text('home'), findsOneWidget);
  });

  test('503 MAINTENANCE from any call covers the app and keeps the login', () async {
    appStatus.attach(session);
    await session.restore();
    expect(session.stage, SessionStage.choosingProfile);
    routes['GET /me/coins'] = () => _err(503, 'MAINTENANCE', 'Soon');
    await expectLater(rewards.coins(), throwsA(isA<ApiException>()));
    expect(appStatus.maintenance, isNotNull);
    expect(session.user, isNotNull);
  });

  testWidgets('an update can be put off, a required one can\'t', (tester) async {
    Map<String, dynamic> update(bool required) => {
      'required': required,
      'available': true,
      'latestVersion': '2.0.0',
      'minVersion': null,
      'storeUrl': 'https://example.com/app',
    };
    routes['GET /app/config'] = () => _ok(config(update: update(false)));
    await show(tester, const Text('home'));
    await appStatus.load();
    await frames(tester);
    expect(find.text('Update available'), findsOneWidget);
    await tester.tap(find.text('Later'));
    await frames(tester);
    expect(find.text('Update available'), findsNothing);
    routes['GET /app/config'] = () => _ok(config(update: update(true)));
    await appStatus.load();
    await frames(tester);
    expect(find.text('Update now'), findsOneWidget);
    expect(find.text('Later'), findsNothing);
  });

  // ---------------------------------------------------------------- links

  test('deep links from push, notifications and the web', () {
    expect(AppLink.parse('{"type":"title","value":"steel-city"}'), isA<TitleLink>());
    expect(AppLink.parse({'type': 'url', 'value': 'https://example.com/x'}), isA<WebLink>());
    expect(AppLink.parse({'type': 'url', 'value': 'intent://x'}), isNull);
    expect(AppLink.parse({'type': 'url', 'value': 'javascript:alert(1)'}), isNull);
    expect((AppLink.parse({'type': 'screen', 'value': '/support/tickets/t9'}) as TicketLink).id, 't9');
    expect((AppLink.parse({'type': 'screen', 'value': '/plans'}) as ScreenLink).screen, AppScreen.plans);
    expect((AppLink.parse({'type': 'screen', 'value': '/account/billing'}) as ScreenLink).screen, AppScreen.billing);
    expect(AppLink.parse({'type': 'screen', 'value': '/unknown'}), isNull);
    expect(AppLink.parse('not json'), isNull);
    expect(AppLink.parse(null), isNull);
    expect((AppLink.fromUri(Uri.parse('https://x.test/r/ab12cd')) as ReferralLink).code, 'AB12CD');
    expect((AppLink.fromUri(Uri.parse('https://x.test/activate?code=K7QM-3XPA')) as ActivateLink).code, 'K7QM-3XPA');
    expect((AppLink.fromUri(Uri.parse('imaxxtv://title/steel-city')) as TitleLink).idOrSlug, 'steel-city');
    expect(AppLink.fromUri(Uri.parse('https://x.test/')), isNull);
    expect(AppLink.shareTitle('Steel City', 'steel-city'), 'Watch Steel City on IMAXX TV');
    expect(AppLink.shareTitle('A', 'a', host: 'x.test'), contains('https://x.test/title/a'));
  });

  test('a friend\'s link before sign-up is applied after it', () async {
    FlutterSecureStorage.setMockInitialValues({});
    await session.restore();
    expect(session.stage, SessionStage.signedOut);
    final links = IncomingLinks()..add(const ReferralLink('ABC123'));
    await Future<void>.delayed(Duration.zero);
    expect(links.take(), isNull);
    expect(await session.tokens.pendingReferral(), 'ABC123');

    routes['POST /me/referral/apply'] = () => _err(503, 'MAINTENANCE');
    await rewards.applyPending();
    expect(await session.tokens.pendingReferral(), 'ABC123', reason: 'kept for the next time');
    routes['POST /me/referral/apply'] = () => _ok({'applied': true, 'refereeCoins': 50});
    await rewards.applyPending();
    expect(bodyOf('POST /me/referral/apply'), {'code': 'ABC123'});
    expect(rewards.applied.value, 50);
    expect(await session.tokens.pendingReferral(), isNull);
  });

  test('push token: PUT after sign-in, DELETE before the sign-out call', () async {
    await session.restore();
    routes['PUT /me/push-token'] = () => _ok({});
    routes['DELETE /me/push-token'] = () => _ok({});
    routes['POST /auth/logout'] = () => _ok({});
    await Push.sendToken(session, 'fcm-1');
    expect(bodyOf('PUT /me/push-token'), {'token': 'fcm-1'});
    session.beforeSignOut = () => Push.unregister(session);
    await session.logout();
    expect(calls.indexOf('DELETE /me/push-token'), lessThan(calls.indexOf('POST /auth/logout')));
    expect(calls, contains('DELETE /me/push-token'));
  });

  // ---------------------------------------------------------------- screens

  testWidgets('inbox: unread, open marks read, mark all read', (tester) async {
    Map<String, dynamic> note(String id, bool read) => {
      'id': id,
      'type': 'content',
      'title': 'Note $id',
      'body': 'Body',
      'imageUrl': null,
      'deepLink': null,
      'read': read,
      'createdAt': DateTime.now().toUtc().toIso8601String(),
    };
    routes['GET /me/notifications'] = () => _ok({
      'items': [note('a', false), note('b', false), note('c', true)],
      'page': 1,
      'limit': 20,
      'total': 3,
      'unread': 2,
    });
    routes['POST /me/notifications/a/read'] = () => _ok({});
    routes['POST /me/notifications/read-all'] = () => _ok({});
    await show(tester, const NotificationsScreen());
    expect(inbox.unread, 2);
    await tester.tap(find.text('Note a'));
    await frames(tester);
    expect(calls, contains('POST /me/notifications/a/read'));
    expect(inbox.unread, 1);
    await tester.tap(find.text('Mark all read'));
    await frames(tester);
    expect(inbox.unread, 0);
    expect(find.text('Mark all read'), findsNothing);
  });

  testWidgets('help: answers, search, contact and legal links', (tester) async {
    routes['GET /app/config'] = () => _ok(config());
    routes['GET /faqs'] = () => _ok([
      {
        'category': 'Billing',
        'items': [
          {'id': '1', 'question': 'How do I cancel?', 'answer': 'In My Space.'},
        ],
      },
    ]);
    await show(tester, const HelpScreen());
    await tester.tap(find.text('How do I cancel?'));
    await frames(tester);
    expect(find.text('In My Space.'), findsOneWidget);
    expect(find.text('help@example.com'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'refund & more');
    await frames(tester);
    expect(calls.last, 'GET /faqs?q=refund+%26+more');
    await tester.drag(find.byType(ListView).first, const Offset(0, -600));
    await frames(tester);
    expect(find.text('Terms of Use'), findsOneWidget);
    expect(find.text('Privacy Policy'), findsOneWidget);
    expect(find.text('Refund Policy'), findsNothing);
  });

  testWidgets('support request: create, reply, close', (tester) async {
    Map<String, dynamic> ticket(String status, List<String> texts) => {
      'id': 't1',
      'number': 12,
      'category': 'account',
      'subject': 'Hello',
      'status': status,
      'lastReplyBy': 'user',
      'messages': [
        for (final m in texts) {'id': m, 'author': 'user', 'body': m, 'staff': null},
      ],
    };
    routes['POST /support/tickets'] = () => _ok(ticket('open', ['Help me']));
    routes['GET /support/tickets/t1'] = () => _ok(ticket('open', ['Help me']));
    routes['POST /support/tickets/t1/messages'] = () => _ok(ticket('open', ['Help me', 'More']));
    routes['POST /support/tickets/t1/close'] = () => _ok(ticket('closed', ['Help me', 'More']));
    await show(tester, const NewTicketScreen());
    await tester.tap(find.text('Send'));
    await frames(tester);
    expect(find.text('Tell us what happened.'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(0), 'Hello');
    await tester.enterText(find.byType(TextField).at(1), 'Help me');
    await tester.tap(find.text('Send'));
    await frames(tester);
    expect(bodyOf('POST /support/tickets'), {'category': 'account', 'subject': 'Hello', 'message': 'Help me'});
    expect(find.text('Request #12'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'More');
    await tester.tap(find.byTooltip('Send'));
    await frames(tester);
    expect(find.text('More'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await frames(tester);
    expect(find.textContaining('This request is closed'), findsOneWidget);
  });

  test('ticket filters and report body', () async {
    routes['GET /support/tickets'] = () => _ok({'items': <Object>[], 'page': 1, 'limit': 20, 'total': 0});
    routes['POST /reports'] = () => _ok({'id': 'r1', 'received': true});
    await support.tickets(open: false);
    expect(calls.last, 'GET /support/tickets?page=1&limit=20&status=closed');
    await support.report('t1', ReportReason.wrongAudio, episodeId: 'e1', message: ' x ');
    expect(bodyOf('POST /reports'), {
      'titleId': 't1',
      'episodeId': 'e1',
      'reason': 'wrong_audio_language',
      'message': 'x',
    });
  });

  testWidgets('report a problem from a title', (tester) async {
    await session.restore();
    routes['POST /reports'] = () => _ok({'id': 'r1', 'received': true});
    await show(
      tester,
      Scaffold(
        body: Builder(
          builder: (c) => TextButton(
            onPressed: () => showReportSheet(c, titleId: 't1', name: 'Steel City'),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await frames(tester);
    await tester.tap(find.text('It keeps buffering'));
    await tester.pump();
    await tester.ensureVisible(find.text('Send report'));
    await tester.tap(find.text('Send report'));
    await frames(tester);
    expect(bodyOf('POST /reports'), {'titleId': 't1', 'reason': 'buffering'});
    expect(find.text('Send report'), findsNothing);
  });

  testWidgets('refer & earn: coins, my code, a friend\'s code', (tester) async {
    routes['GET /me/coins'] = () => _ok({
      'balance': 120,
      'rupeeValue': 12,
      'expiringIn30Days': 20,
      'items': [
        {'amount': 120, 'kind': 'referral_bonus', 'note': null, 'expiresAt': null, 'createdAt': null},
      ],
      'page': 1,
      'limit': 20,
      'total': 1,
    });
    routes['GET /me/referral'] = () => _ok({
      'code': 'RAHUL1',
      'shareUrl': 'https://example.com/r/RAHUL1',
      'enabled': true,
      'rules': {'referrerCoins': 100, 'refereeCoins': 50, 'qualifyOn': 'signup', 'coinValue': 0.1},
      'stats': {'invited': 2, 'verified': 1, 'rewarded': 1, 'coinsEarned': 100},
      'referredBy': null,
    });
    routes['POST /me/referral/apply'] = () => _err(400, 'OWN_CODE');
    await show(tester, const RewardsScreen());
    expect(find.text('Worth ₹12 off your next payment'), findsOneWidget);
    expect(find.text('RAHUL1'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'rahul1');
    await tester.ensureVisible(find.text('Add code'));
    await tester.tap(find.text('Add code'));
    await frames(tester);
    expect(find.text('You can\'t use your own code.'), findsOneWidget);
  });

  testWidgets('my details: only what changed is sent', (tester) async {
    await session.restore();
    routes['PATCH /me'] = () => _err(409, 'PHONE_TAKEN');
    await show(tester, const EditAccountScreen());
    await tester.enterText(find.byType(TextField).at(1), '9123456780');
    await tester.tap(find.text('Offers'));
    await tester.pump();
    await tester.tap(find.text('Save'));
    await frames(tester);
    expect(bodyOf('PATCH /me'), {
      'phone': '9123456780',
      'notificationPrefs': {'offers': true},
    });
    expect(find.text('Save'), findsOneWidget, reason: 'stays open with the error');
  });
}
