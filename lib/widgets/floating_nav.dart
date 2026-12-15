import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';
import 'common.dart';

class NavItem {
  const NavItem(this.icon, this.activeIcon, this.label);
  final IconData icon, activeIcon;
  final String label;
}

/// Netflix-style floating glass bottom bar with a sliding selection pill.
class FloatingNav extends StatelessWidget {
  const FloatingNav({
    super.key,
    required this.items,
    required this.index,
    required this.onTap,
    this.accent = AppColors.gold,
  });

  final List<NavItem> items;
  final int index;
  final ValueChanged<int> onTap;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(Gap.navMargin, 0, Gap.navMargin, bottom + 10),
      child: Glass(
        radius: 32,
        blur: 28,
        color: const Color(0xCC1A1A1E),
        child: SizedBox(
          height: Gap.navHeight,
          child: LayoutBuilder(
            builder: (context, c) {
              final w = c.maxWidth / items.length;
              return Stack(
                children: [
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 320),
                    curve: Curves.easeOutBack,
                    left: w * index + 6,
                    top: 6,
                    bottom: 6,
                    width: w - 12,
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(26),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      for (var i = 0; i < items.length; i++)
                        Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              onTap(i);
                            },
                            child: _NavButton(item: items[i], selected: i == index, accent: accent),
                          ),
                        ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({required this.item, required this.selected, required this.accent});
  final NavItem item;
  final bool selected;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final color = selected ? accent : AppColors.textMuted;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        AnimatedScale(
          scale: selected ? 1.08 : 1,
          duration: const Duration(milliseconds: 220),
          child: Icon(selected ? item.activeIcon : item.icon, color: color, size: 24),
        ),
        const SizedBox(height: 3),
        AnimatedDefaultTextStyle(
          duration: const Duration(milliseconds: 220),
          style: AppText.label.copyWith(color: color),
          child: Text(item.label),
        ),
      ],
    );
  }
}
