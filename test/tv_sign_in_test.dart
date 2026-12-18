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
import 'package:imaxxtv/ui/tv/tv_app.dart';

http.Response _ok(Object data) => http.Response(jsonEncode({'success': true, 'data': data}), 200);

Map<String, dynamic> _profile(String id, String name, {bool locked = false}) => {
  'id': id,
  'name': name,
  'avatar': 'avatar_01',
  'isLocked': locked,
  'requiresPin': locked,
};

/// Device-code sign-in on a television, driven by the remote.
void main() {
  testWidgets('code → approved on the phone → locked profile → PIN pad → signed in', (tester) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    FlutterSecureStorage.setMockInitialValues({});
    TokenStore.tvPlatform = 'fire_tv';
    addTearDown(() => TokenStore.tvPlatform = null);

    var polls = 0;
    Map<String, dynamic>? codeBody, pinBody;
    final client = MockClient((req) async {
      switch ('${req.method} ${req.url.path.replaceFirst('/api/v1', '')}') {
        case 'POST /auth/device/code':
          codeBody = jsonDecode(req.body) as Map<String, dynamic>;
          return _ok({
            'deviceCode': 'd' * 32,
            'userCode': 'K7QM-3XPA',
            'verificationUrl': 'http://localhost:3000/activate',
            'expiresIn': 600,
            'interval': 5,
          });
        case 'POST /auth/device/token':
          if (++polls < 2) return _ok({'status': 'pending'});
          return _ok({
            'status': 'approved',
            'accessToken': 'a',
            'refreshToken': 'r' * 20,
            'user': {'id': 'u1', 'name': 'Rahul'},
          });
        case 'GET /profiles':
          return _ok({
            'accountHasPin': true,
            'profiles': [_profile('p1', 'Rahul', locked: true)],
          });
        case 'POST /profiles/p1/verify-pin':
          pinBody = jsonDecode(req.body) as Map<String, dynamic>;
          return _ok({});
        case 'GET /profiles/p1':
          return _ok(_profile('p1', 'Rahul'));
      }
      return http.Response('{"success":false,"error":{"code":"NOT_FOUND","message":"x"}}', 404);
    });
    final old = session;
    final tokens = TokenStore();
    session = Session(
      tokens: tokens,
      api: ApiClient(tokens, client: client),
    );
    addTearDown(() => session = old);

    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const TvApp());
    await tester.pumpAndSettle();

    Future<void> press(LogicalKeyboardKey k) async {
      await tester.sendKeyEvent(k);
      await tester.pumpAndSettle();
    }

    await press(LogicalKeyboardKey.arrowUp);
    for (var i = 0; i < 3; i++) {
      await press(LogicalKeyboardKey.arrowRight);
    }
    for (final c in ['K', '7', 'Q', 'M', 'X', 'P', 'A']) {
      expect(find.text(c), findsOneWidget);
    }
    expect((codeBody!['device'] as Map)['platform'], 'fire_tv');
    expect(find.textContaining('localhost'), findsNothing);

    await tester.pump(const Duration(seconds: 5)); // pending
    expect(find.text("Who's watching?"), findsNothing);
    await tester.pump(const Duration(seconds: 5)); // approved
    await tester.pumpAndSettle();
    expect(find.text("Who's watching?"), findsOneWidget);

    await press(LogicalKeyboardKey.select); // the profile
    expect(find.text('Enter the PIN for Rahul'), findsOneWidget);
    await press(LogicalKeyboardKey.select); // 1
    await press(LogicalKeyboardKey.arrowRight);
    await press(LogicalKeyboardKey.select); // 2
    await press(LogicalKeyboardKey.select); // 2
    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.select); // 5
    expect(pinBody, {'pin': '1225'});
    expect(session.stage, SessionStage.watching);
    expect(find.text('Home'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
