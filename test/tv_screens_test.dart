import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:imaxxtv/core/account/inbox.dart';
import 'package:imaxxtv/core/api/api_client.dart';
import 'package:imaxxtv/core/app/app_status.dart';
import 'package:imaxxtv/core/auth/session.dart';
import 'package:imaxxtv/core/auth/token_store.dart';
import 'package:imaxxtv/core/catalogue/catalogue_repository.dart';
import 'package:imaxxtv/theme/app_theme.dart';
import 'package:imaxxtv/ui/tv/screens/tv_browse_screen.dart';
import 'package:imaxxtv/ui/tv/screens/tv_details_screen.dart';
import 'package:imaxxtv/ui/tv/screens/tv_help_screens.dart';
import 'package:imaxxtv/ui/tv/screens/tv_title_actions.dart';
import 'package:imaxxtv/ui/tv/tv_status_gate.dart';
import 'package:imaxxtv/ui/tv/tv_theme.dart';

http.Response _json(int status, Map<String, dynamic> body) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json; charset=utf-8'});
http.Response _ok(Object? data) => _json(200, {'success': true, 'data': data});

Map<String, dynamic> _card(int i) => {
  'id': 't$i',
  'type': 'movie',
  'title': 'Film $i',
  'slug': 'film-$i',
  'ageRating': 'UA13',
  'releaseYear': 2024,
};

/// The big-screen pages added for APP_API.md, used with arrows + OK + Back only.
void main() {
  final calls = <String>[];
  final bodies = <dynamic>[];
  final routes = <String, http.Response Function(http.Request)>{};

  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    FlutterSecureStorage.setMockInitialValues({'auth.accessToken': 'tok', 'auth.refreshToken': 'r' * 20});
    final client = MockClient((req) async {
      final path = req.url.path.replaceFirst('/api/v1', '');
      calls.add('${req.method} $path${req.url.hasQuery ? '?${req.url.query}' : ''}');
      bodies.add(req.body.isEmpty ? null : jsonDecode(req.body));
      return (routes['${req.method} $path'] ??
          (_) => _json(404, {
            'success': false,
            'error': {'code': 'NOT_FOUND', 'message': 'x'},
          }))(req);
    });
    final tokens = TokenStore();
    session = Session(
      tokens: tokens,
      api: ApiClient(tokens, client: client),
    );
    final profile = {'id': 'p1', 'name': 'Rahul', 'avatar': 'avatar_01'};
    routes.addAll({
      'GET /me': (_) => _ok({'id': 'u1', 'name': 'Rahul'}),
      'GET /profiles': (_) => _ok({
        'accountHasPin': false,
        'profiles': [profile],
      }),
      'GET /profiles/p1': (_) => _ok(profile),
      'GET /titles/film-1': (_) => _ok({
        ..._card(1),
        'synopsis': 'A story',
        'genres': <Object>[],
        'categories': [
          {'id': 'c1', 'name': 'Kannada', 'slug': 'kannada'},
        ],
        'cast': [
          {'personId': 'x1', 'name': 'Asha'},
        ],
        'crew': <Object>[],
        'isComingSoon': false,
        'hasTrailer': false,
        'seasons': <Object>[],
        'rating': {'average': 4.25, 'count': 8, 'distribution': <String, int>{}},
        'viewer': {
          'inWatchlist': false,
          'resume': null,
          'myReview': {'id': 'r1', 'rating': 4, 'body': 'nice', 'status': 'published'},
        },
      }),
      'GET /titles/t1/similar': (_) => _ok([_card(8)]),
      'PUT /titles/t1/review': (_) => _ok({
        'review': {'id': 'r1', 'rating': 3, 'body': 'nice', 'status': 'published'},
        'summary': {'average': 4.0, 'count': 9, 'distribution': <String, int>{}},
      }),
      'POST /reports': (_) => _ok({'id': 'x', 'received': true}),
      'GET /people/x1': (_) => _ok({
        'id': 'x1',
        'name': 'Asha',
        'bio': 'Actor',
        'titles': [_card(1)],
      }),
      'GET /browse': (r) {
        final page = int.parse(r.url.queryParameters['page']!);
        return _ok({
          'items': [for (var i = 0; i < (page == 1 ? 24 : 4); i++) _card(100 * page + i)],
          'page': page,
          'limit': 24,
          'total': 28,
        });
      },
      'GET /me/notifications': (_) => _ok({
        'items': [
          {
            'id': 'n1',
            'type': 'content',
            'title': 'New film',
            'body': 'Watch it',
            'read': false,
            'createdAt': '2026-12-20T10:00:00Z',
            'deepLink': {'type': 'title', 'value': 'film-1'},
          },
        ],
        'page': 1,
        'limit': 20,
        'total': 1,
        'unread': 1,
      }),
      'POST /me/notifications/n1/read': (_) => _ok({'read': true}),
      'GET /faqs': (_) => _ok([
        {
          'category': 'General',
          'items': [
            {'id': 'f1', 'question': 'How?', 'answer': 'Like this'},
          ],
        },
      ]),
      'GET /pages/terms': (_) => _ok({'slug': 'terms', 'title': 'Terms', 'body': '# Rules\n\nBe kind.', 'version': 1}),
      'DELETE /playback/devices/d9': (_) => _ok({'released': true}),
    });
    await session.restore();
    await session.selectProfile('p1');
    await catalogue.ensureSource(); // the API has titles: no bundled catalogue
  });

  setUp(() {
    calls.clear();
    bodies.clear();
    appStatus = AppStatus();
    inbox = Inbox();
  });

  Future<void> frames(WidgetTester t) async {
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> show(WidgetTester t, Widget home) async {
    t.view.physicalSize = const Size(1920, 1080);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        builder: (_, child) => TvCanvas(child: TvStatusGate(child: child!)),
        home: home,
      ),
    );
    await frames(t);
  }

  Future<void> press(WidgetTester t, LogicalKeyboardKey k, [int times = 1]) async {
    for (var i = 0; i < times; i++) {
      await t.sendKeyEvent(k);
      await frames(t);
    }
  }

  const ok = LogicalKeyboardKey.select, down = LogicalKeyboardKey.arrowDown, right = LogicalKeyboardKey.arrowRight;

  testWidgets('title page: rating, report, cast and category pages', (t) async {
    final m = (await t.runAsync(() => catalogue.resolve('film-1')))!;
    await show(t, TvDetailsScreen(media: m));
    expect(find.textContaining('★ 4.3 (8)'), findsOneWidget);

    await press(t, right, 2); // Play → My List → Rate
    await press(t, ok);
    expect(find.byType(TvRatingScreen), findsOneWidget);
    await press(t, LogicalKeyboardKey.arrowLeft); // 4 → 3
    await press(t, ok);
    expect(bodies[calls.indexOf('PUT /titles/t1/review')], {'rating': 3, 'body': 'nice'});
    expect(find.text('Rated 3/5'), findsOneWidget);
    expect(find.textContaining('★ 4.0 (9)'), findsOneWidget);

    await press(t, down); // Report is on the second line
    await press(t, ok);
    await press(t, down);
    await press(t, ok);
    expect(bodies[calls.indexOf('POST /reports')], {'titleId': 't1', 'reason': 'buffering'});
    expect(find.byType(TvReportScreen), findsNothing);

    await press(t, down); // → cast
    await press(t, ok);
    expect(find.byType(TvPersonScreen), findsOneWidget);
    expect(find.text('Actor'), findsOneWidget);
    await t.binding.handlePopRoute();
    await frames(t);
    await press(t, down); // → categories
    await press(t, ok);
    expect(find.byType(TvBrowseScreen), findsOneWidget);
    expect(calls.last, contains('category=kannada'));
  });

  testWidgets('browse: pages load as the remote goes down, sort and type', (t) async {
    await show(
      t,
      const TvBrowseScreen(
        title: 'Drama',
        filter: BrowseFilter(genre: 'drama'),
      ),
    );
    expect(calls.where((c) => c.startsWith('GET /browse')).length, 1);
    await press(t, down, 3);
    expect(calls.where((c) => c.contains('page=2')).length, 1);
    await press(t, LogicalKeyboardKey.arrowUp, 4);
    await press(t, ok);
    expect(calls.last, contains('type=movie'));
    await press(t, right);
    await press(t, ok);
    expect(calls.last, contains('sort=release'));
  });

  testWidgets('screen limit: OK stops a device and asks to play again', (t) async {
    Object? again;
    await show(
      t,
      Builder(
        builder: (context) => TextButton(
          autofocus: true,
          onPressed: () async => again = await Navigator.of(context).push(
            TvScreenLimitScreen.route(
              ApiException(
                'SCREEN_LIMIT_REACHED',
                'x',
                status: 409,
                details: {
                  'activeDevices': [
                    {'deviceId': 'd9', 'deviceName': 'Pixel'},
                  ],
                },
              ),
            ),
          ),
          child: const Text('play'),
        ),
      ),
    );
    await press(t, ok);
    expect(find.text('Pixel'), findsOneWidget);
    await press(t, ok);
    expect(calls, contains('DELETE /playback/devices/d9'));
    expect(again, isTrue);
  });

  testWidgets('notifications: OK marks read and opens the title', (t) async {
    await show(t, const TvInboxScreen());
    expect(find.text('New film'), findsOneWidget);
    await press(t, ok);
    expect(calls, contains('POST /me/notifications/n1/read'));
    expect(find.byType(TvDetailsScreen), findsOneWidget);
    expect(inbox.unread, 0);
  });

  testWidgets('help: answers, contact, legal text; maintenance and update covers', (t) async {
    Map<String, dynamic> config({bool down = false, bool old = false}) => {
      'maintenance': {'enabled': down, 'message': 'Back at 3', 'endsAt': null},
      'update': {'required': old, 'available': true, 'latestVersion': '2.0'},
      'support': {'email': 'help@example.com'},
      'legal': <String, Object>{},
      'pages': [
        {'slug': 'terms', 'title': 'Terms'},
      ],
    };
    routes['GET /app/config'] = (_) => _ok(config());
    await show(t, const TvHelpScreen());
    expect(find.textContaining('help@example.com'), findsOneWidget);
    await press(t, ok);
    expect(find.text('Like this'), findsOneWidget);
    await press(t, down);
    await press(t, ok);
    expect(find.text('Be kind.'), findsOneWidget);

    routes['GET /app/config'] = (_) => _ok(config(down: true));
    await appStatus.load();
    await frames(t);
    expect(find.text('Back at 3'), findsOneWidget);
    routes['GET /app/config'] = (_) => _ok(config(old: true));
    await press(t, ok); // Try again has the focus
    expect(find.text('Update IMAXX TV'), findsOneWidget);
    routes['GET /app/config'] = (_) => _ok(config());
    await press(t, ok);
    expect(find.text('Update IMAXX TV'), findsNothing);
    expect(find.text('Be kind.'), findsOneWidget);
  });
}
