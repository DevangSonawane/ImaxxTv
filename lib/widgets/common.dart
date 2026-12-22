import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';

/// Shrinks slightly while pressed — the tactile feel used on every tappable card.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child, this.onTap, this.scale = 0.96});
  final Widget child;
  final VoidCallback? onTap;
  final double scale;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _set(true),
      onTapUp: (_) => _set(false),
      onTapCancel: () => _set(false),
      onTap: widget.onTap == null
          ? null
          : () {
              HapticFeedback.selectionClick();
              widget.onTap!();
            },
      child: AnimatedScale(
        scale: _down ? widget.scale : 1,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// Frosted glass panel.
class Glass extends StatelessWidget {
  const Glass({
    super.key,
    required this.child,
    this.radius = 16,
    this.blur = 24,
    this.color = const Color(0xB31C1C20),
    this.border = true,
  });
  final Widget child;
  final double radius;
  final double blur;
  final Color color;
  final bool border;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(radius),
            border: border ? Border.all(color: AppColors.stroke) : null,
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Filled gold CTA (Play) or translucent secondary (My List).
class CtaButton extends StatelessWidget {
  const CtaButton({
    super.key,
    required this.label,
    required this.icon,
    this.primary = true,
    this.onTap,
    this.height = 44,
    this.gradient = AppColors.goldGradient,
  });
  final String label;
  final IconData icon;
  final bool primary;
  final VoidCallback? onTap;
  final double height;
  final Gradient gradient;

  @override
  Widget build(BuildContext context) {
    final fg = primary ? AppColors.onGold : AppColors.text;
    return Pressable(
      onTap: onTap ?? () {},
      scale: 0.97,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          gradient: primary ? gradient : null,
          color: primary ? null : Colors.white.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(8),
          border: primary ? null : Border.all(color: AppColors.stroke),
        ),
        alignment: Alignment.center,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: fg, size: 24),
            const SizedBox(width: 6),
            Text(label, style: AppText.button.copyWith(color: fg)),
          ],
        ),
      ),
    );
  }
}

/// Netflix-style rounded filter chip.
class PillChip extends StatelessWidget {
  const PillChip({
    super.key,
    required this.label,
    this.selected = false,
    this.dropdown = false,
    this.onTap,
    this.accent = AppColors.gold,
  });
  final String label;
  final bool selected;
  final bool dropdown;
  final VoidCallback? onTap;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: selected ? accent.withValues(alpha: 0.16) : Colors.white.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: selected ? accent : AppColors.strokeStrong, width: 1),
        ),
        alignment: Alignment.center,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: AppText.chip.copyWith(color: selected ? accent : AppColors.text)),
            if (dropdown) ...[
              const SizedBox(width: 2),
              Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: selected ? accent : AppColors.text),
            ],
          ],
        ),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.subtitle, this.onMore});
  final String title;
  final String? subtitle;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(Gap.page, Gap.xl, Gap.page, Gap.s + 2),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppText.railTitle),
                if (subtitle != null && subtitle!.isNotEmpty) Text(subtitle!, style: AppText.caption),
              ],
            ),
          ),
          if (onMore != null)
            GestureDetector(
              onTap: onMore,
              child: const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
            ),
        ],
      ),
    );
  }
}

/// Dot separated meta line, e.g. "2026 • Hindi • Thriller".
class MetaLine extends StatelessWidget {
  const MetaLine(this.items, {super.key, this.style, this.center = false});
  final List<String> items;
  final TextStyle? style;
  final bool center;

  @override
  Widget build(BuildContext context) {
    final s = style ?? AppText.caption.copyWith(color: AppColors.text.withValues(alpha: 0.85));
    return Wrap(
      alignment: center ? WrapAlignment.center : WrapAlignment.start,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Container(
                width: 3,
                height: 3,
                decoration: BoxDecoration(color: s.color, shape: BoxShape.circle),
              ),
            ),
          Text(items[i], style: i == 0 ? s.copyWith(fontWeight: FontWeight.w700) : s),
        ],
      ],
    );
  }
}

class GoldBadge extends StatelessWidget {
  const GoldBadge(this.text, {super.key, this.gradient = AppColors.goldGradient});
  final String text;
  final Gradient gradient;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
      decoration: BoxDecoration(gradient: gradient, borderRadius: BorderRadius.circular(3)),
      child: Text(
        text,
        style: AppText.label.copyWith(color: AppColors.onGold, fontWeight: FontWeight.w800),
      ),
    );
  }
}

/// Smooth slide-up + fade route used for detail pages.
class SmoothRoute<T> extends PageRouteBuilder<T> {
  SmoothRoute(Widget page, {String? name})
    : super(
        settings: RouteSettings(name: name),
        transitionDuration: const Duration(milliseconds: 380),
        reverseTransitionDuration: const Duration(milliseconds: 280),
        pageBuilder: (_, _, _) => page,
        transitionsBuilder: (_, a, _, child) {
          final c = CurvedAnimation(parent: a, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
          return FadeTransition(
            opacity: c,
            child: SlideTransition(
              position: Tween(begin: const Offset(0, 0.06), end: Offset.zero).animate(c),
              child: child,
            ),
          );
        },
      );
}
