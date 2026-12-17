import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Netflix-style animated brand intro using the IMAXX TV wordmark
/// (`assets/brand/wordmark_tv.png`):
/// 1. the wordmark emerges from pure black with a subtle warm gold glow,
/// 2. a soft metallic glint sweeps across the gold lettering,
/// 3. the logo zooms toward the viewer and fades away to reveal the app.
class SplashOverlay extends StatefulWidget {
  const SplashOverlay({super.key, required this.onDone});
  final VoidCallback onDone;

  @override
  State<SplashOverlay> createState() => _SplashOverlayState();
}

class _SplashOverlayState extends State<SplashOverlay> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  )
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) widget.onDone();
    })
    ..forward();

  Animation<double> _phase(double a, double b, [Curve curve = Curves.easeOutCubic]) =>
      CurvedAnimation(parent: _c, curve: Interval(a, b, curve: curve));

  late final _fadeIn = _phase(0.0, 0.24, Curves.easeOut);
  late final _settle = _phase(0.0, 0.42, Curves.easeOutCubic);
  late final _sheen = _phase(0.24, 0.66, Curves.easeInOutSine);
  late final _zoom = _phase(0.66, 1.0, Curves.easeInCubic);
  late final _logoOut = _phase(0.70, 0.94, Curves.easeIn);
  late final _bgOut = _phase(0.78, 1.0, Curves.easeIn);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final logoWidth = math.min(MediaQuery.sizeOf(context).width * 0.68, 300.0);

    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final inAlpha = _fadeIn.value;
        final outAlpha = 1.0 - _logoOut.value;
        final logoOpacity = (inAlpha * outAlpha).clamp(0.0, 1.0);
        final scale = (0.86 + 0.14 * _settle.value) + (0.72 * _zoom.value);
        final glowAlpha = (0.22 * math.sin(math.pi * _c.value)).clamp(0.0, 0.22);

        // Sweep a diagonal highlight strictly across the opaque pixels of the wordmark.
        final s = _sheen.value;
        final sweepX = -1.4 + 2.8 * s;
        final sheenActive = s > 0.0 && s < 1.0;

        Widget logo = Image.asset(
          'assets/brand/wordmark_tv.png',
          width: logoWidth,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.high,
          isAntiAlias: true,
        );

        if (sheenActive) {
          logo = ShaderMask(
            blendMode: BlendMode.srcATop,
            shaderCallback: (bounds) => LinearGradient(
              begin: Alignment(sweepX - 0.35, -0.4),
              end: Alignment(sweepX + 0.35, 0.4),
              colors: const [
                Colors.transparent,
                Color(0x66FFF8DF),
                Colors.transparent,
              ],
              stops: const [0.0, 0.5, 1.0],
            ).createShader(bounds),
            child: logo,
          );
        }

        return Opacity(
          opacity: (1.0 - _bgOut.value).clamp(0.0, 1.0),
          child: ColoredBox(
            color: Colors.black,
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (glowAlpha > 0)
                  Container(
                    width: logoWidth * 1.4,
                    height: logoWidth * 0.7,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          AppColors.gold.withValues(alpha: glowAlpha),
                          AppColors.goldDeep.withValues(alpha: glowAlpha * 0.35),
                          Colors.transparent,
                        ],
                        stops: const [0.0, 0.45, 1.0],
                      ),
                    ),
                  ),
                Opacity(
                  opacity: logoOpacity,
                  child: Transform.scale(
                    scale: scale,
                    child: logo,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
