import 'package:flutter/material.dart';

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
              asset: 'assets/brand/wordmark_tv.png',
              label: 'IMAXX TV',
              onTap: () => onChanged(World.tv),
            ),
          ),
          const SizedBox(width: Gap.m),
          Expanded(
            child: _WorldPill(
              active: world == World.bites,
              gradient: AppColors.emberGradient,
              asset: 'assets/brand/wordmark_mini.png',
              label: 'IMAXX MINI',
              onTap: () => onChanged(World.bites),
            ),
          ),
        ],
      ),
    );
  }
}

/// One world button. The gold logo is always shown in its own colours (never
/// tinted): the selected pill gets a gold border and glow, the other is dimmed.
class _WorldPill extends StatelessWidget {
  const _WorldPill({
    required this.active,
    required this.gradient,
    required this.asset,
    required this.label,
    required this.onTap,
  });
  final bool active;
  final Gradient gradient;
  final String asset, label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const r = 16.0, border = 1.6;
    const dur = Duration(milliseconds: 280);
    final glow = gradient.colors[1];
    return Semantics(
      button: true,
      selected: active,
      label: label,
      child: Pressable(
        onTap: onTap,
        child: AnimatedContainer(
          duration: dur,
          curve: Curves.easeOutCubic,
          height: 52,
          padding: const EdgeInsets.all(border),
          decoration: BoxDecoration(
            // Gold ring when selected, a hairline otherwise.
            gradient: active ? gradient : null,
            color: active ? null : AppColors.stroke,
            borderRadius: BorderRadius.circular(r),
            boxShadow: [
              BoxShadow(
                color: glow.withValues(alpha: active ? 0.28 : 0),
                blurRadius: 18,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: AnimatedContainer(
            duration: dur,
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(r - border),
              // A warm dark fill so the gold logo reads clearly on the selected pill.
              gradient: active
                  ? LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color.alphaBlend(glow.withValues(alpha: 0.16), AppColors.bgElevated),
                        AppColors.bgElevated,
                      ],
                    )
                  : null,
              color: active ? null : AppColors.bgElevated,
            ),
            alignment: Alignment.center,
            child: AnimatedOpacity(
              duration: dur,
              opacity: active ? 1 : 0.45,
              child: AnimatedScale(
                duration: dur,
                curve: Curves.easeOutCubic,
                scale: active ? 1 : 0.94,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Image.asset(
                    asset,
                    height: 22,
                    excludeFromSemantics: true,
                    filterQuality: FilterQuality.high,
                    isAntiAlias: true,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
