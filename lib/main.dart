import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/account/inbox.dart';
import 'core/account/push.dart';
import 'core/account/rewards.dart';
import 'core/app/app_info.dart';
import 'core/app/app_status.dart';
import 'core/auth/google_auth.dart';
import 'core/auth/session.dart';
import 'core/auth/token_store.dart';
import 'core/catalogue/catalogue_repository.dart';
import 'core/downloads/downloads.dart';
import 'core/links/incoming_links.dart';
import 'core/payments/billing.dart';
import 'core/settings/playback_settings.dart';
import 'screens/auth/auth_widgets.dart' show showToast;
import 'screens/auth/welcome_screen.dart';
import 'screens/links.dart';
import 'screens/profiles/pin_sheet.dart';
import 'screens/profiles/whos_watching_screen.dart';
import 'screens/root_shell.dart';
import 'screens/splash_screen.dart';
import 'screens/startup/startup_gate.dart';
import 'theme/app_theme.dart';
import 'ui/tv/tv_app.dart';
import 'ui/tv/tv_platform.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  playbackSettings.load();
  await AppInfo.load(); // version and model go with the first API call

  // Android TV / Google TV / Fire TV get the big-screen UI from the same APK.
  if (await TvPlatform.isBigScreen()) {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    catalogue.platform = 'tv';
    TokenStore.tvPlatform = await TvPlatform.name();
    _watchProfile();
    _watchBilling();
    _watchStatus();
    runApp(const TvApp(restoreSession: true));
    return;
  }

  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(AppTheme.overlayStyle);
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  _watchProfile();
  _watchBilling();
  _watchStatus();
  // Phones only: a television has no storage for films, no push and no referral links.
  downloads.attach(session);
  rewards.attach();
  incomingLinks.listen();
  push.start(session);
  _forgetGoogle();
  runApp(const ImaxxApp());
}

/// Maintenance, updates, contact details and legal pages (`GET /app/config`), and the inbox
/// badge: at launch and whenever the app comes back.
void _watchStatus() {
  appStatus.attach(session);
  appStatus.load();
  inbox.attach(session);
  AppLifecycleListener(
    onResume: () {
      appStatus.load();
      if (session.stage == SessionStage.watching) {
        inbox.tryRefresh();
        downloads.sync(); // does nothing on televisions: no downloads are open there
      }
    },
  );
}

/// After a sign-out, "Continue with Google" asks which account to use.
void _forgetGoogle() {
  var last = session.stage;
  session.addListener(() {
    if (session.stage == last) return;
    last = session.stage;
    if (last == SessionStage.signedOut) GoogleAuth.forget();
  });
}

/// What the account can watch: loaded with the profile, and again whenever the app comes
/// back, since a plan may have been bought on the phone or the website meanwhile.
void _watchBilling() {
  billing.attach(session);
  AppLifecycleListener(
    onResume: () {
      if (session.stage == SessionStage.watching) billing.tryRefresh();
    },
  );
}

/// Drops the last profile's my-list state when another one starts watching.
void _watchProfile() {
  var last = session.activeProfile?.id;
  session.addListener(() {
    final id = session.activeProfile?.id;
    if (id == last) return;
    last = id;
    catalogue.onProfileChanged();
  });
}

final appNavigatorKey = GlobalKey<NavigatorState>();

class ImaxxApp extends StatefulWidget {
  const ImaxxApp({super.key, this.restoreSession = true});

  /// Tests turn this off so no secure storage / network is touched.
  final bool restoreSession;

  @override
  State<ImaxxApp> createState() => _ImaxxAppState();
}

class _ImaxxAppState extends State<ImaxxApp> {
  bool _splash = true;

  @override
  void initState() {
    super.initState();
    // Restore the saved session while the splash plays.
    if (widget.restoreSession) session.restore();
    catalogue.api.onProfileLocked = _unlockActiveProfile;
    incomingLinks.addListener(_openLink);
    session.addListener(_openLink);
    push.message.addListener(_showPush);
    rewards.applied.addListener(_showReferral);
  }

  @override
  void dispose() {
    incomingLinks.removeListener(_openLink);
    session.removeListener(_openLink);
    push.message.removeListener(_showPush);
    rewards.applied.removeListener(_showReferral);
    super.dispose();
  }

  /// Opens the link or notification the app was started with, once a profile is watching.
  void _openLink() {
    // After the frame: a stage change first clears the screens that are open.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = appNavigatorKey.currentContext;
      if (!mounted || ctx == null) return;
      final link = incomingLinks.take();
      if (link != null) openAppLink(ctx, link);
    });
  }

  void _showPush() {
    final m = push.message.value;
    final ctx = appNavigatorKey.currentContext;
    if (m == null || ctx == null) return;
    final link = m.link;
    ScaffoldMessenger.of(ctx)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(m.body.isEmpty ? m.title : '${m.title}\n${m.body}'),
          action: link == null ? null : SnackBarAction(label: 'Open', onPressed: () => openAppLink(ctx, link)),
        ),
      );
  }

  void _showReferral() {
    final coins = rewards.applied.value;
    final ctx = appNavigatorKey.currentContext;
    if (coins == null || ctx == null) return;
    showToast(ctx, coins > 0 ? 'Your friend\'s code was added: $coins coins.' : 'Your friend\'s code was added.');
  }

  /// `403 PROFILE_LOCKED` from a catalogue call: the profile's unlock on this device
  /// ran out. Ask for the PIN (`verify-pin`) and retry; cancel → "Who's watching".
  Future<bool> _unlockActiveProfile() async {
    final p = session.activeProfile;
    final ctx = appNavigatorKey.currentContext;
    if (p == null || ctx == null) return false;
    final pin = await askPin(
      ctx,
      title: 'Profile Lock is on.',
      subtitle: 'Enter your PIN to keep watching as ${p.name}.',
      verify: (pin) => session.unlockProfile(p.id, pin),
    );
    if (pin == null) session.switchProfile();
    return pin != null;
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'IMAXX TV',
      navigatorKey: appNavigatorKey,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark,
      scrollBehavior: const PremiumScrollBehavior(),
      builder: (context, child) => StartupGate(child: child!),
      // The app builds under the splash so it is ready the moment the splash fades.
      home: AnnotatedRegion<SystemUiOverlayStyle>(
        value: AppTheme.overlayStyle,
        child: Stack(
          children: [
            AuthGate(enabled: widget.restoreSession),
            if (_splash) Positioned.fill(child: SplashOverlay(onDone: () => setState(() => _splash = false))),
          ],
        ),
      ),
    );
  }
}

/// Picks the root screen from the session stage: welcome → "Who's watching" → home.
/// When the stage changes, any pushed screens (sign-in steps, settings) are cleared.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key, this.enabled = true});

  /// When false (tests), shows the home shell directly.
  final bool enabled;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late SessionStage _stage = session.stage;

  @override
  void initState() {
    super.initState();
    session.addListener(_onSession);
  }

  @override
  void dispose() {
    session.removeListener(_onSession);
    super.dispose();
  }

  void _onSession() {
    if (session.stage == _stage) return;
    setState(() => _stage = session.stage);
    appNavigatorKey.currentState?.popUntil((r) => r.isFirst);
    final reason = session.expiredReason;
    if (_stage == SessionStage.signedOut && reason != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showToast(context, reason);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return const RootShell();
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 350),
      child: switch (_stage) {
        SessionStage.loading => const ColoredBox(key: ValueKey('loading'), color: Colors.black),
        SessionStage.signedOut => const WelcomeScreen(key: ValueKey('welcome')),
        SessionStage.choosingProfile => const WhosWatchingScreen(key: ValueKey('profiles')),
        SessionStage.watching => RootShell(key: ValueKey('home-${session.activeProfile?.id}')),
      },
    );
  }
}
