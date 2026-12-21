import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/auth/session.dart';
import 'core/auth/token_store.dart';
import 'core/catalogue/catalogue_repository.dart';
import 'core/payments/billing.dart';
import 'core/settings/playback_settings.dart';
import 'screens/auth/welcome_screen.dart';
import 'screens/profiles/pin_sheet.dart';
import 'screens/profiles/whos_watching_screen.dart';
import 'screens/root_shell.dart';
import 'screens/splash_screen.dart';
import 'theme/app_theme.dart';
import 'ui/tv/tv_app.dart';
import 'ui/tv/tv_platform.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  playbackSettings.load();

  // Android TV / Google TV / Fire TV get the big-screen UI from the same APK.
  if (await TvPlatform.isBigScreen()) {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    catalogue.platform = 'tv';
    TokenStore.tvPlatform = await TvPlatform.name();
    _watchProfile();
    _watchBilling();
    runApp(const TvApp(restoreSession: true));
    return;
  }

  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(AppTheme.overlayStyle);
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  _watchProfile();
  _watchBilling();
  runApp(const ImaxxApp());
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
