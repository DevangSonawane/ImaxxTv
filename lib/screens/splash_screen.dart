import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Animated brand intro, built from layers cut from the logo (assets/brand/splash_*.png):
/// 1. the camera frame / grill draws in,
/// 2. the film reel (side + face, as one wheel) rolls into place, its face spinning
///    in the logo's perspective,
/// 3. "IMAXX TV · DIGITAL PRIVATE LIMITED" rises in,
/// then the whole layer fades to reveal the app.
class SplashOverlay extends StatefulWidget {
  const SplashOverlay({super.key, required this.onDone});
  final VoidCallback onDone;

  @override
  State<SplashOverlay> createState() => _SplashOverlayState();
}

/// Layer boxes in the logo's 1024px space, relative to the cropped area (x 300, y 210).
/// The reel is cut as one wheel: its cylinder side and its front face.
const _w = 440.0, _h = 602.0;
const _frame = Rect.fromLTWH(0, 0, 440, 438);
const _reelSide = Rect.fromLTWH(129, 80, 279, 275);
const _reelFace = Rect.fromLTWH(169, 80, 239, 275);
const _text = Rect.fromLTWH(0, 438, 440, 164);

/// Horizontal / vertical radius of the reel face in the logo (119 / 137).
const _squash = 119 / 137;

class _SplashOverlayState extends State<SplashOverlay> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 3200))
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) widget.onDone();
    })
    ..forward();

  Animation<double> _phase(double a, double b, [Curve curve = Curves.easeOutCubic]) =>
      CurvedAnimation(parent: _c, curve: Interval(a, b, curve: curve));

  late final _frameIn = _phase(0.0, 0.28);
  late final _reelIn = _phase(0.2, 0.66, Curves.easeOutQuart);
  late final _textIn = _phase(0.6, 0.84);
  late final _out = _phase(0.9, 1.0, Curves.easeIn);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final width = math.min(MediaQuery.sizeOf(context).width * 0.62, 320.0);
    final k = width / _w;
    Rect box(Rect r) => Rect.fromLTWH(r.left * k, r.top * k, r.width * k, r.height * k);

    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final f = _frameIn.value, r = _reelIn.value, t = _textIn.value;
        // The wheel rolls in from the left along the grill while its face turns 1.5 times.
        final roll = Offset(-70 * k * (1 - r), 0);
        final reelOpacity = (r * 2.5).clamp(0.0, 1.0);
        final spin = -(1 - r) * math.pi * 3;

        return Opacity(
          opacity: 1 - _out.value,
          child: ColoredBox(
            color: Colors.black,
            child: Center(
              child: Transform.scale(
                scale: 1 + 0.04 * _out.value,
                child: SizedBox(
                  width: _w * k,
                  height: _h * k,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      // 1. Camera frame / grill: fades in while settling from slightly larger.
                      Positioned.fromRect(
                        rect: box(_frame),
                        child: Opacity(
                          opacity: f,
                          child: Transform.scale(
                            scale: 1.08 - 0.08 * f,
                            child: Image.asset('assets/brand/splash_frame.png', fit: BoxFit.fill),
                          ),
                        ),
                      ),
                      // 2a. Reel side (the cylinder): travels with the face. A turning cylinder's
                      // side looks the same at every angle, so it moves but does not rotate.
                      Positioned.fromRect(
                        rect: box(_reelSide),
                        child: Transform.translate(
                          offset: roll,
                          child: Opacity(
                            opacity: reelOpacity,
                            child: Image.asset('assets/brand/splash_reel_side.png', fit: BoxFit.fill),
                          ),
                        ),
                      ),
                      // 2b. Reel face: an ellipse in the logo's perspective, so it turns in
                      // "circle space": un-squash, rotate, squash back.
                      Positioned.fromRect(
                        rect: box(_reelFace),
                        child: Transform.translate(
                          offset: roll,
                          child: Opacity(
                            opacity: reelOpacity,
                            child: Transform(
                              alignment: Alignment.center,
                              transform: Matrix4.diagonal3Values(_squash, 1, 1)
                                ..rotateZ(spin)
                                ..multiply(Matrix4.diagonal3Values(1 / _squash, 1, 1)),
                              child: Image.asset('assets/brand/splash_reel_face.png', fit: BoxFit.fill),
                            ),
                          ),
                        ),
                      ),
                      // 3. Wordmark rises in.
                      Positioned.fromRect(
                        rect: box(_text),
                        child: Opacity(
                          opacity: t,
                          child: Transform.translate(
                            offset: Offset(0, 18 * k * (1 - t)),
                            child: Image.asset('assets/brand/splash_text.png', fit: BoxFit.fill),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
