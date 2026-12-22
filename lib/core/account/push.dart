import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../api/api_client.dart';
import '../auth/session.dart';
import '../links/app_link.dart';
import '../links/incoming_links.dart';
import 'inbox.dart';

/// Firebase settings of this platform's app in the project, from the console. Passed as
/// `--dart-define`s, so the app builds and runs without them (push is then off).
const _apiKey = String.fromEnvironment('FIREBASE_API_KEY');
const _appId = String.fromEnvironment('FIREBASE_APP_ID');
const _senderId = String.fromEnvironment('FIREBASE_SENDER_ID');
const _projectId = String.fromEnvironment('FIREBASE_PROJECT_ID', defaultValue: 'imaxx-2d192');

/// Push notifications on phones: registers this device's Firebase token after sign-in
/// (`PUT /me/push-token`), again when Firebase changes it, and removes it before sign-out.
class Push {
  Push({this.configured = _apiKey != '' && _appId != '' && _senderId != ''});

  final bool configured;

  /// A message arrived while the app is open: the system shows nothing then.
  final message = ValueNotifier<({String title, String body, AppLink? link})?>(null);

  FirebaseMessaging? _fcm;
  StreamSubscription<String>? _refreshed;

  Future<void> start(Session s) async {
    if (!configured) return;
    try {
      await Firebase.initializeApp(
        options: const FirebaseOptions(
          apiKey: _apiKey,
          appId: _appId,
          messagingSenderId: _senderId,
          projectId: _projectId,
        ),
      );
      _fcm = FirebaseMessaging.instance;
    } catch (e) {
      debugPrint('Push: Firebase could not start: $e');
      return;
    }
    s.beforeSignOut = () => unregister(s);
    FirebaseMessaging.onMessageOpenedApp.listen(_opened);
    FirebaseMessaging.onMessage.listen((m) {
      inbox.tryRefresh();
      final n = m.notification;
      if (n?.title != null) {
        message.value = (title: n!.title!, body: n.body ?? '', link: AppLink.parse(m.data['deepLink']));
      }
    });
    var last = SessionStage.loading;
    void follow() {
      if (s.stage == last) return;
      last = s.stage;
      if (last == SessionStage.watching) unawaited(register(s));
    }

    s.addListener(follow);
    follow();
    final first = await _fcm!.getInitialMessage();
    if (first != null) _opened(first);
  }

  void _opened(RemoteMessage m) => incomingLinks.add(AppLink.parse(m.data['deepLink']));

  /// Asks for permission the first time, then sends the token.
  Future<void> register(Session s) async {
    final fcm = _fcm;
    if (fcm == null) return;
    try {
      final p = await fcm.requestPermission();
      if (p.authorizationStatus == AuthorizationStatus.denied) return;
      // The backend sends to FCM registration tokens; register() would give it an installation
      // ID it doesn't take.
      // ignore: deprecated_member_use
      final token = await fcm.getToken();
      if (token != null) await sendToken(s, token);
      // ignore: deprecated_member_use
      _refreshed ??= fcm.onTokenRefresh.listen((t) {
        if (s.user != null) sendToken(s, t).catchError((_) {});
      });
    } catch (e) {
      debugPrint('Push: could not register: $e');
    }
  }

  static Future<void> sendToken(Session s, String token) => s.api.put('/me/push-token', body: {'token': token});

  /// `DELETE /me/push-token` needs a login, so it runs before the sign-out call.
  static Future<void> unregister(Session s) async {
    try {
      await s.api.delete('/me/push-token');
    } on ApiException catch (_) {}
  }
}

Push push = Push();
