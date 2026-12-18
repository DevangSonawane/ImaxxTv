import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../theme/app_theme.dart';
import '../tv_theme.dart';

/// Anything the remote can land on: scales up with a gold ring when focused,
/// runs [onSelect] on OK / Enter, and scrolls itself into view.
class TvFocusable extends StatefulWidget {
  const TvFocusable({
    super.key,
    required this.child,
    this.onSelect,
    this.onFocus,
    this.autofocus = false,
    this.focusNode,
    this.radius = 12,
    this.scale = TvSize.focusScale,
    this.ring = true,
  });

  final Widget child;
  final VoidCallback? onSelect;
  final VoidCallback? onFocus;
  final bool autofocus;
  final FocusNode? focusNode;
  final double radius;
  final double scale;
  final bool ring;

  @override
  State<TvFocusable> createState() => _TvFocusableState();
}

class _TvFocusableState extends State<TvFocusable> {
  bool _focused = false;

  void _onFocusChange(bool f) {
    setState(() => _focused = f);
    if (!f) return;
    widget.onFocus?.call();
    Scrollable.ensureVisible(
      context,
      alignment: 0.5,
      alignmentPolicy: ScrollPositionAlignmentPolicy.explicit,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent || widget.onSelect == null) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.select ||
        k == LogicalKeyboardKey.enter ||
        k == LogicalKeyboardKey.numpadEnter ||
        k == LogicalKeyboardKey.gameButtonA) {
      widget.onSelect!();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: widget.focusNode,
      autofocus: widget.autofocus,
      onFocusChange: _onFocusChange,
      onKeyEvent: _onKey,
      child: GestureDetector(
        // Mouse / touch (some TVs have pointer remotes, e.g. LG Magic Remote).
        onTap: widget.onSelect,
        child: AnimatedScale(
          scale: _focused ? widget.scale : 1,
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(widget.radius + 4),
              border: Border.all(color: _focused && widget.ring ? AppColors.gold : Colors.transparent, width: 4),
              boxShadow: _focused && widget.ring
                  ? [BoxShadow(color: AppColors.gold.withValues(alpha: 0.35), blurRadius: 28)]
                  : null,
            ),
            padding: const EdgeInsets.all(4),
            child: ClipRRect(borderRadius: BorderRadius.circular(widget.radius), child: widget.child),
          ),
        ),
      ),
    );
  }
}

/// A pill button for the big screen (Play, More info…). Gold fill when focused.
class TvButton extends StatefulWidget {
  const TvButton({super.key, required this.label, this.icon, required this.onSelect, this.autofocus = false});
  final String label;
  final IconData? icon;
  final VoidCallback onSelect;
  final bool autofocus;

  @override
  State<TvButton> createState() => _TvButtonState();
}

class _TvButtonState extends State<TvButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final fg = _focused ? AppColors.onGold : AppColors.text;
    return Focus(
      autofocus: widget.autofocus,
      onFocusChange: (f) => setState(() => _focused = f),
      onKeyEvent: (_, e) {
        if (e is KeyDownEvent &&
            (e.logicalKey == LogicalKeyboardKey.select ||
                e.logicalKey == LogicalKeyboardKey.enter ||
                e.logicalKey == LogicalKeyboardKey.numpadEnter ||
                e.logicalKey == LogicalKeyboardKey.gameButtonA)) {
          widget.onSelect();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: GestureDetector(
        onTap: widget.onSelect,
        child: AnimatedScale(
          scale: _focused ? 1.06 : 1,
          duration: const Duration(milliseconds: 140),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 18),
            decoration: BoxDecoration(
              gradient: _focused ? AppColors.goldGradient : null,
              color: _focused ? null : Colors.white.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(40),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.icon != null) ...[Icon(widget.icon, color: fg, size: 32), const SizedBox(width: 12)],
                Text(widget.label, style: TvText.button.copyWith(color: fg)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
