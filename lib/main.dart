import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'screens/root_shell.dart';
import 'screens/splash_screen.dart';
import 'theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(AppTheme.overlayStyle);
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(const ImaxxApp());
}

class ImaxxApp extends StatefulWidget {
  const ImaxxApp({super.key});

  @override
  State<ImaxxApp> createState() => _ImaxxAppState();
}

class _ImaxxAppState extends State<ImaxxApp> {
  bool _splash = true;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'IMAXX TV',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark,
      scrollBehavior: const PremiumScrollBehavior(),
      // The app builds under the splash so it is ready the moment the splash fades.
      home: AnnotatedRegion<SystemUiOverlayStyle>(
        value: AppTheme.overlayStyle,
        child: Stack(children: [
          const RootShell(),
          if (_splash) Positioned.fill(child: SplashOverlay(onDone: () => setState(() => _splash = false))),
        ]),
      ),
    );
  }
}
