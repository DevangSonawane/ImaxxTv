import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// Avatar ids the API stores (`avatar_01` … `avatar_12`).
final avatarIds = [for (var i = 1; i <= 12; i++) 'avatar_${i.toString().padLeft(2, '0')}'];

/// Colour pairs for each avatar, drawn in code so no image assets are needed.
const _palettes = [
  [Color(0xFFF2C14E), Color(0xFFC08A1E)],
  [Color(0xFF3D7BF7), Color(0xFF1C4FC2)],
  [Color(0xFFE5484D), Color(0xFFA61F2A)],
  [Color(0xFF30A46C), Color(0xFF18794E)],
  [Color(0xFF8E4EC6), Color(0xFF5B2A8C)],
  [Color(0xFFF76B15), Color(0xFFBD4B07)],
  [Color(0xFF12A594), Color(0xFF0D6F64)],
  [Color(0xFFD6409F), Color(0xFF9E1F70)],
  [Color(0xFF8D8D93), Color(0xFF55555B)],
  [Color(0xFF5EB1EF), Color(0xFF2B7BBF)],
  [Color(0xFFA18072), Color(0xFF6E5246)],
  [Color(0xFFBDEE63), Color(0xFF7DA62F)],
];

int _index(String id) {
  final n = int.tryParse(id.replaceAll(RegExp(r'\D'), ''));
  return n == null ? id.hashCode.abs() % _palettes.length : (n - 1) % _palettes.length;
}

/// Rounded-square profile avatar with a simple face, or a "KIDS" tile.
class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({super.key, required this.avatar, this.size = 96, this.kids = false});
  final String avatar;
  final double size;
  final bool kids;

  @override
  Widget build(BuildContext context) {
    final c = _palettes[_index(avatar)];
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.08),
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: c),
      ),
      child: kids
          ? Center(
              child: FittedBox(
                child: Padding(
                  padding: EdgeInsets.all(size * 0.12),
                  child: Text(
                    'KIDS',
                    style: AppText.display.copyWith(
                      fontSize: size * 0.3,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.5,
                      color: Colors.white,
                      shadows: const [Shadow(color: Color(0x55000000), blurRadius: 6, offset: Offset(0, 2))],
                    ),
                  ),
                ),
              ),
            )
          : CustomPaint(painter: _FacePainter(_index(avatar))),
    );
  }
}

class _FacePainter extends CustomPainter {
  _FacePainter(this.variant);
  final int variant;

  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()..color = Colors.white;
    final eyeY = s.height * 0.40, r = s.width * 0.055;
    // Eyes: round, or "happy" arcs on odd variants.
    if (variant.isOdd) {
      final arc = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = s.width * 0.045
        ..strokeCap = StrokeCap.round;
      for (final x in [0.34, 0.66]) {
        canvas.drawArc(Rect.fromCircle(center: Offset(s.width * x, eyeY + r), radius: r * 1.4), 3.4, 2.6, false, arc);
      }
    } else {
      canvas.drawCircle(Offset(s.width * 0.34, eyeY), r, p);
      canvas.drawCircle(Offset(s.width * 0.66, eyeY), r, p);
    }
    // Smile.
    final smile = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = s.width * 0.05
      ..strokeCap = StrokeCap.round;
    final w = variant % 3 == 0 ? 0.42 : 0.34;
    final rect = Rect.fromCenter(
      center: Offset(s.width / 2, s.height * 0.56),
      width: s.width * w,
      height: s.height * 0.26,
    );
    canvas.drawArc(rect, 0.35, 2.44, false, smile);
  }

  @override
  bool shouldRepaint(_FacePainter old) => old.variant != variant;
}
