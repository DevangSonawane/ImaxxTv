import 'dart:async';

import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import '../help/help_screen.dart';
import '../help/page_screen.dart';
import 'auth_widgets.dart';
import 'forgot_password_screen.dart';
import 'sign_in_screen.dart';
import 'sign_up_screen.dart';

/// First screen for signed-out users: swipeable pitch pages, "Sign In" top right,
/// "Get Started" at the bottom.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _Slide {
  const _Slide(this.title, this.body, [this.icon]);
  final String title, body;
  final IconData? icon;
}

const _slides = [
  _Slide('Unlimited movies, shows and more', 'Watch anywhere. Cancel anytime.'),
  _Slide(
    'Download and go',
    'Save your favourites easily and always have something to watch.',
    Icons.download_for_offline_rounded,
  ),
  _Slide('No pesky contracts', 'Join today, cancel anytime.', Icons.verified_user_rounded),
  _Slide('Watch everywhere', 'Stream on your phone, tablet, laptop and TV.', Icons.devices_rounded),
];

const _posters = [
  'poster_bba.jpg',
  '0jXODrLs7E8.jpg',
  '4CDh4BDOYgc.jpg',
  'poster_v3.jpg',
  '4_O-DqVFZps.jpg',
  '6Rx8ulKCfJE.jpg',
  'DGca5KsM7d4.jpg',
  'poster_prankster.jpg',
  'G1COEr67xUY.jpg',
  'Tcpdn-k2l_s.jpg',
  'WT3pyeQxtpI.jpg',
  'hxEA4fByPxE.jpg',
  'kwgM9fTppog.jpg',
  'lExU2snGSkQ.jpg',
  'rfVmU5Txs8I.jpg',
  'tb-8uyKtCj8.jpg',
  'uxT911n1L0g.jpg',
  'y2cWpmAjOMA.jpg',
];

class _WelcomeScreenState extends State<WelcomeScreen> {
  final _pages = PageController();
  int _page = 0;
  Timer? _auto;

  @override
  void initState() {
    super.initState();
    _auto = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!_pages.hasClients) return;
      _pages.animateToPage(
        (_page + 1) % _slides.length,
        duration: const Duration(milliseconds: 600),
        curve: Curves.easeInOutCubic,
      );
    });
  }

  @override
  void dispose() {
    _auto?.cancel();
    _pages.dispose();
    super.dispose();
  }

  void _signIn() => Navigator.of(context).push(SmoothRoute(const SignInScreen(), name: signInRouteName));
  void _getStarted() => Navigator.of(context).push(SmoothRoute(const SignUpScreen()));

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // Poster wall behind the first slide; fades out as you swipe on.
          AnimatedBuilder(
            animation: _pages,
            builder: (_, _) {
              final p = _pages.hasClients && _pages.position.haveDimensions ? _pages.page ?? 0 : 0.0;
              return Opacity(opacity: (1 - p).clamp(0.0, 1.0), child: const _PosterWall());
            },
          ),
          PageView.builder(
            controller: _pages,
            itemCount: _slides.length,
            onPageChanged: (i) => setState(() => _page = i),
            itemBuilder: (_, i) => _SlideView(_slides[i], first: i == 0),
          ),
          // Top bar
          Positioned(
            top: pad.top,
            left: 0,
            right: 0,
            child: SizedBox(
              height: 56,
              child: Row(
                children: [
                  const SizedBox(width: 18),
                  Image.asset('assets/brand/wordmark_tv.png', height: 22),
                  const Spacer(),
                  TextButton(
                    onPressed: () => Navigator.of(context).push(SmoothRoute(const HelpScreen())),
                    child: Text('HELP', style: AppText.label.copyWith(fontSize: 12.5, letterSpacing: 0.6)),
                  ),
                  TextButton(
                    onPressed: () => LegalPage.privacy.open(context),
                    child: Text('PRIVACY', style: AppText.label.copyWith(fontSize: 12.5, letterSpacing: 0.6)),
                  ),
                  TextButton(
                    onPressed: _signIn,
                    child: Text('SIGN IN', style: AppText.label.copyWith(fontSize: 12.5, letterSpacing: 0.6)),
                  ),
                  const SizedBox(width: 6),
                ],
              ),
            ),
          ),
          // Dots + CTA
          Positioned(
            left: 20,
            right: 20,
            bottom: pad.bottom + 18,
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < _slides.length; i++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 250),
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        width: i == _page ? 9 : 7,
                        height: i == _page ? 9 : 7,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: i == _page ? AppColors.gold : Colors.white.withValues(alpha: 0.35),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 22),
                AuthButton(label: 'GET STARTED', onTap: _getStarted),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SlideView extends StatelessWidget {
  const _SlideView(this.s, {required this.first});
  final _Slide s;
  final bool first;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 0, 28, 140),
      child: Column(
        mainAxisAlignment: first ? MainAxisAlignment.end : MainAxisAlignment.center,
        children: [
          if (s.icon != null) ...[
            ShaderMask(
              shaderCallback: (r) => AppColors.goldGradient.createShader(r),
              child: Icon(s.icon, size: 120, color: Colors.white),
            ),
            const SizedBox(height: 36),
          ],
          Text(
            s.title,
            textAlign: TextAlign.center,
            style: AppText.display.copyWith(fontSize: first ? 32 : 28, height: 1.15),
          ),
          const SizedBox(height: 14),
          Text(
            s.body,
            textAlign: TextAlign.center,
            style: AppText.body.copyWith(fontSize: 16, color: AppColors.text),
          ),
        ],
      ),
    );
  }
}

/// Tilted grid of posters under a dark gradient.
class _PosterWall extends StatelessWidget {
  const _PosterWall();

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        OverflowBox(
          maxWidth: double.infinity,
          maxHeight: double.infinity,
          child: Transform.rotate(
            angle: -0.18,
            child: SizedBox(
              width: 620,
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var i = 0; i < 30; i++)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: Image.asset(
                        'assets/images/port/${_posters[i % _posters.length]}',
                        width: 116,
                        height: 172,
                        fit: BoxFit.cover,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xCC000000), Color(0x66000000), Color(0xE6000000), Colors.black],
              stops: [0, 0.3, 0.62, 0.8],
            ),
          ),
        ),
      ],
    );
  }
}
