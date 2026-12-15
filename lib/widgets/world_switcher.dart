import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/app_theme.dart';
import 'common.dart';

/// The two big top buttons (like JioHotstar | Tadka). Switching swaps the
/// whole app "world": content, accent colour and bottom navigation.
enum World { tv, bites }

class WorldSwitcher extends StatelessWidget {
  const WorldSwitcher({super.key, required this.world, required this.onChanged});
  final World world;
  final ValueChanged<World> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(Gap.page, Gap.s, Gap.page, Gap.s),
      child: Row(
        children: [
          Expanded(
            child: _WorldPill(
              active: world == World.tv,
              gradient: AppColors.goldGradient,
              onTap: () => onChanged(World.tv),
              child: (fg) => Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.play_circle_fill_rounded, color: fg, size: 22),
                  const SizedBox(width: 6),
                  Text(
                    'IMAXX',
                    style: GoogleFonts.inter(fontSize: 19, fontWeight: FontWeight.w900, color: fg, letterSpacing: 0.6),
                  ),
                  const SizedBox(width: 3),
                  Text(
                    'TV',
                    style: GoogleFonts.inter(fontSize: 19, fontWeight: FontWeight.w400, color: fg, letterSpacing: 0.6),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: Gap.m),
          Expanded(
            child: _WorldPill(
              active: world == World.bites,
              gradient: AppColors.emberGradient,
              onTap: () => onChanged(World.bites),
              child: (fg) => Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.local_fire_department_rounded, color: fg, size: 22),
                  const SizedBox(width: 4),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'IMAXX MINI',
                        style: GoogleFonts.archivoBlack(
                          fontSize: 16,
                          color: fg,
                          letterSpacing: 1.2,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WorldPill extends StatelessWidget {
  const _WorldPill({required this.active, required this.gradient, required this.onTap, required this.child});
  final bool active;
  final Gradient gradient;
  final VoidCallback onTap;
  final Widget Function(Color fg) child;

  @override
  Widget build(BuildContext context) {
    const r = 16.0;
    const dur = Duration(milliseconds: 280);
    return Pressable(
      onTap: onTap,
      child: Container(
        height: 52,
        padding: const EdgeInsets.all(1.6), // gradient border thickness
        decoration: BoxDecoration(
          gradient: gradient,
          borderRadius: BorderRadius.circular(r),
          boxShadow: active
              ? [
                  BoxShadow(
                    color: gradient.colors[1].withValues(alpha: 0.35),
                    blurRadius: 18,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: AnimatedContainer(
          duration: dur,
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            color: active ? Colors.transparent : AppColors.bgElevated,
            borderRadius: BorderRadius.circular(r - 1.6),
          ),
          alignment: Alignment.center,
          child: TweenAnimationBuilder<Color?>(
            duration: dur,
            tween: ColorTween(end: active ? AppColors.onGold : AppColors.text),
            builder: (_, c, _) => child(c ?? AppColors.text),
          ),
        ),
      ),
    );
  }
}
