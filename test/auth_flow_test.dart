import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:imaxxtv/core/api/api_client.dart';
import 'package:imaxxtv/core/auth/session.dart';
import 'package:imaxxtv/core/auth/token_store.dart';
import 'package:imaxxtv/main.dart';
import 'package:imaxxtv/screens/root_shell.dart';

Map<String, dynamic> _user() => {
  'id': 'u1',
  'email': 'viewer@example.com',
  'phone': null,
  'name': 'Rahul',
  'emailVerified': true,
  'hasPassword': true,
  'hasParentalPin': true,
};

Map<String, dynamic> _profile(String id, String name, {bool locked = false}) => {
  'id': id,
  'name': name,
  'avatar': 'avatar_0${id.substring(1)}',
  'isKids': false,
  'maxAgeRating': 'A',
  'language': 'en',
  'isPrimary': id == 'p1',
  'isLocked': locked,
  'requiresPin': locked,
};

http.Response _ok(Object data, [int status = 200]) =>
    http.Response(jsonEncode({'success': true, 'data': data}), status, headers: {'content-type': 'application/json'});

http.Response _err(int status, String code, [Map<String, dynamic>? details]) => http.Response(
  jsonEncode({
    'success': false,
    'error': {'code': code, 'message': code, 'details': ?details},
  }),
  status,
);

void main() {
  late List<String> calls;
  late List<Map<String, dynamic>> bodies;

  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    FlutterSecureStorage.setMockInitialValues({});
    calls = [];
    bodies = [];
    final client = MockClient((req) async {
      final path = req.url.path.replaceFirst('/api/v1', '');
      calls.add('${req.method} $path');
      final body = req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>;
      bodies.add(body);
      switch ('${req.method} $path') {
        case 'POST /auth/login':
          if (body['password'] != 'Movie@2026') return _err(401, 'INVALID_CREDENTIALS');
          return _ok({
            'accessToken': 'access-token-1',
            'accessTokenExpiresIn': 900,
            'refreshToken': 'refresh-token-1234567890',
            'user': _user(),
            'isNewUser': false,
          });
        case 'GET /profiles':
          return _ok({
            'accountHasPin': true,
            'maxProfiles': 5,
            'profiles': [_profile('p1', 'Rahul'), _profile('p2', 'Private', locked: true)],
          });
        case 'POST /profiles/p2/verify-pin':
          return body['pin'] == '1234'
              ? _ok({'unlocked': true, 'expiresIn': 43200})
              : _err(403, 'PIN_INVALID', {'attemptsLeft': 4});
        case 'GET /profiles/p2':
          return _ok(_profile('p2', 'Private'));
        case 'GET /me':
          return _ok(_user());
      }
      return _err(404, 'ROUTE_NOT_FOUND');
    });
    final tokens = TokenStore();
    session = Session(
      tokens: tokens,
      api: ApiClient(tokens, client: client),
    );
  });

  /// Pumps ~1s of frames: enough for route transitions and mocked requests.
  Future<void> frames(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> boot(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const ImaxxApp());
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100)); // splash + restore
    }
  }

  testWidgets('sign in → wrong password error → sign in → PIN-locked profile → home', (tester) async {
    await boot(tester);
    expect(find.text('GET STARTED'), findsOneWidget);

    await tester.tap(find.text('SIGN IN'));
    await frames(tester);
    expect(find.text('Use a Sign-In Code'), findsOneWidget);

    await tester.enterText(find.byType(TextField).at(0), 'viewer@example.com');
    await tester.enterText(find.byType(TextField).at(1), 'wrongpass1');
    await tester.tap(find.text('Sign In').last);
    await frames(tester);
    expect(find.textContaining('Incorrect email/phone or password'), findsOneWidget);
    expect(bodies.last['device']['deviceId'], isA<String>());
    expect(bodies.last['email'], 'viewer@example.com');

    await tester.enterText(find.byType(TextField).at(1), 'Movie@2026');
    await tester.tap(find.text('Sign In').last);
    await frames(tester);
    await frames(tester);
    expect(find.text('Who\'s Watching?'), findsOneWidget);
    expect(find.text('Private'), findsOneWidget);
    expect(find.byIcon(Icons.lock_rounded), findsOneWidget);
    expect(await session.tokens.refreshToken(), 'refresh-token-1234567890');

    // Locked profile asks for the PIN; a wrong one shows attempts left.
    await tester.tap(find.text('Private'));
    await frames(tester);
    expect(find.text('Profile Lock is on.'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, '9999');
    await frames(tester);
    expect(find.textContaining('4 tries left'), findsOneWidget);

    await tester.enterText(find.byType(TextField).last, '1234');
    await frames(tester);
    await frames(tester);
    expect(session.stage, SessionStage.watching);
    expect(session.activeProfile?.name, 'Private');
    expect(find.byType(RootShell), findsOneWidget);
    expect(calls, containsAllInOrder(['POST /profiles/p2/verify-pin', 'GET /profiles/p2']));
  });

  testWidgets('expired access token refreshes once and retries', (tester) async {
    var refreshed = 0;
    final client = MockClient((req) async {
      final path = req.url.path.replaceFirst('/api/v1', '');
      if (path == '/auth/refresh') {
        refreshed++;
        return _ok({'accessToken': 'new-access', 'refreshToken': 'new-refresh-token-1234567890'});
      }
      if (path == '/me') {
        return req.headers['Authorization'] == 'Bearer new-access' ? _ok(_user()) : _err(401, 'TOKEN_EXPIRED');
      }
      return _err(404, 'ROUTE_NOT_FOUND');
    });
    final tokens = TokenStore();
    await tokens.save({'accessToken': 'old-access', 'refreshToken': 'old-refresh-token-1234567890'});
    final s = Session(
      tokens: tokens,
      api: ApiClient(tokens, client: client),
    );
    final results = await Future.wait([s.refreshUser(), s.refreshUser()]);
    expect(results.map((u) => u.name), ['Rahul', 'Rahul']);
    expect(refreshed, 1, reason: 'refresh tokens are single-use, so concurrent calls must share one refresh');
    expect(await tokens.refreshToken(), 'new-refresh-token-1234567890');
  });
}
