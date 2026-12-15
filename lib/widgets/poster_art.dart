import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../data/mock_data.dart';
import '../theme/app_theme.dart';

/// Generated, deterministic placeholder artwork for a title (no network images).
/// Swap for `Image.network(media.posterUrl)` once the API lands.
class PosterArt extends StatelessWidget {
  const PosterArt({
    super.key,
    required this.media,
    this.showTitle = true,
    this.titleSize = 15,
    this.landscape = false,
    this.showBrand = true,
    this.bottomInset = 0,
  });

  final Media media;
  final bool showTitle;
  final double titleSize;
  final bool landscape;
  final bool showBrand;

  /// Extra space under the title, e.g. when a badge or rank number sits there.
  final double bottomInset;

  static const _fonts = ['Bebas Neue', 'Anton', 'Playfair Display', 'Cinzel', 'Oswald', 'Archivo Black'];

  static TextStyle titleStyle(Media m, double size) {
    final family = _fonts[m.seed % _fonts.length];
    final serif = family == 'Playfair Display' || family == 'Cinzel';
    return GoogleFonts.getFont(
      family,
      fontSize: size,
      fontWeight: serif ? FontWeight.w700 : FontWeight.w400,
      color: Colors.white,
      height: 0.95,
      letterSpacing: serif ? 0.5 : 1.0,
      shadows: const [Shadow(blurRadius: 12, color: Colors.black54)],
    );
  }

  /// Shrinks the font until the longest word fits on one line (no mid-word breaks).
  double fitSize(String text, double size, double maxWidth) => fitTitle(media, text, size, maxWidth);

  /// Largest size <= [size] at which every word fits on a line (no mid-word breaks)
  /// and the whole title fits in [maxLines].
  static double fitTitle(Media m, String text, double size, double maxWidth, {int maxLines = 3}) {
    final longest = text.split(' ').reduce((a, b) => a.length >= b.length ? a : b);
    var s = size;
    while (s > 8) {
      final word = TextPainter(
        text: TextSpan(text: longest, style: titleStyle(m, s)),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      final all = TextPainter(
        text: TextSpan(text: text, style: titleStyle(m, s)),
        textDirection: TextDirection.ltr,
        maxLines: maxLines,
      )..layout(maxWidth: maxWidth);
      if (word.width <= maxWidth * 0.86 && !all.didExceedMaxLines) break;
      s -= 1;
    }
    return s;
  }

  /// Real key art when the title has it: the matching orientation first, else a cover crop of the other.
  String? get _art => landscape ? (media.landscapeArt ?? media.portraitArt) : (media.portraitArt ?? media.landscapeArt);

  @override
  Widget build(BuildContext context) {
    final art = _art;
    // Official posters already carry the title (and branding): draw neither over them.
    final baked = art != null && art == media.portraitArt && media.posterHasTitle;
    final drawTitle = showTitle && !baked;
    final painted = CustomPaint(painter: _PosterPainter(media.palette, media.seed, landscape));
    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (art == null)
            painted
          else ...[
            Image.asset(art, fit: BoxFit.cover, gaplessPlayback: true, errorBuilder: (_, _, _) => painted),
            if (drawTitle)
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Colors.black87],
                    stops: [0.5, 1],
                  ),
                ),
              ),
          ],
          if (showBrand && media.original && !baked)
            Positioned(
              top: 6,
              left: 6,
              child: ShaderMask(
                shaderCallback: (r) => AppColors.goldGradient.createShader(r),
                child: Text(
                  'I',
                  style: GoogleFonts.anton(fontSize: titleSize * 1.3, color: Colors.white),
                ),
              ),
            ),
          if (drawTitle)
            Positioned(
              left: 8,
              right: 8,
              bottom: (landscape ? 10 : 14) + bottomInset,
              child: LayoutBuilder(
                builder: (context, c) {
                  final text = media.title.toUpperCase();
                  final style = titleStyle(media, fitSize(text, titleSize, c.maxWidth));
                  return Text(
                    text,
                    textAlign: landscape ? TextAlign.left : TextAlign.center,
                    maxLines: 3,
                    style: style,
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _PosterPainter extends CustomPainter {
  _PosterPainter(this.p, this.seed, this.landscape);
  final Palette p;
  final int seed;
  final bool landscape;

  @override
  void paint(Canvas canvas, Size s) {
    final r = math.Random(seed);
    final rect = Offset.zero & s;

    // Base wash.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [p.a, p.b],
        ).createShader(rect),
    );

    // Light source / glow.
    final glowC = Offset(s.width * (0.25 + r.nextDouble() * 0.5), s.height * (0.18 + r.nextDouble() * 0.25));
    final glowR = s.shortestSide * (0.7 + r.nextDouble() * 0.4);
    canvas.drawCircle(
      glowC,
      glowR,
      Paint()
        ..shader = RadialGradient(
          colors: [p.glow.withValues(alpha: 0.85), p.glow.withValues(alpha: 0.25), p.glow.withValues(alpha: 0)],
          stops: const [0, 0.35, 1],
        ).createShader(Rect.fromCircle(center: glowC, radius: glowR)),
    );

    final silhouette = Paint()..color = Colors.black.withValues(alpha: 0.82);
    switch (seed % 3) {
      case 0: // Figure
        final cx = s.width * (0.4 + r.nextDouble() * 0.2);
        final headR = s.width * (landscape ? 0.07 : 0.13);
        final headY = s.height * 0.42;
        canvas.drawCircle(Offset(cx, headY), headR, silhouette);
        final body = Path()
          ..moveTo(cx - headR * 0.6, headY + headR * 0.8)
          ..quadraticBezierTo(cx - headR * 3.2, headY + headR * 1.6, cx - headR * 3.6, s.height)
          ..lineTo(cx + headR * 3.6, s.height)
          ..quadraticBezierTo(cx + headR * 3.2, headY + headR * 1.6, cx + headR * 0.6, headY + headR * 0.8)
          ..close();
        canvas.drawPath(body, silhouette);
      case 1: // Skyline
        var x = 0.0;
        while (x < s.width) {
          final w = s.width * (0.06 + r.nextDouble() * 0.12);
          final h = s.height * (0.18 + r.nextDouble() * 0.38);
          canvas.drawRect(Rect.fromLTWH(x, s.height - h, w - 1.5, h), silhouette);
          x += w;
        }
      default: // Mountains
        final path = Path()..moveTo(0, s.height);
        var x = 0.0;
        path.lineTo(0, s.height * 0.7);
        while (x < s.width) {
          x += s.width * (0.15 + r.nextDouble() * 0.2);
          path.lineTo(x, s.height * (0.45 + r.nextDouble() * 0.3));
        }
        path
          ..lineTo(s.width, s.height)
          ..close();
        canvas.drawPath(path, silhouette);
    }

    // Grain-ish diagonal light streaks for texture.
    final streak = Paint()
      ..color = Colors.white.withValues(alpha: 0.035)
      ..strokeWidth = 1;
    for (var i = 0; i < 6; i++) {
      final y = r.nextDouble() * s.height;
      canvas.drawLine(Offset(0, y), Offset(s.width, y - s.width * 0.6), streak);
    }

    // Bottom vignette so titles read.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, Colors.black.withValues(alpha: 0.75)],
          stops: const [0.45, 1],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(covariant _PosterPainter old) => old.seed != seed || old.landscape != landscape;
}
