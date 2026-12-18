import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../theme/app_theme.dart';

/// Big-screen sizes. The TV app lays out on a fixed 1920×1080 canvas
/// (see [TvCanvas]), so these are real 1080p pixels — the same numbers as
/// shared/design-tokens.json → "tv", used by the web, Apple TV and Roku apps.
class TvSize {
  TvSize._();
  static const double w = 1920, h = 1080;
  static const double safeX = 96, safeY = 54; // 5% overscan safe area
  static const double posterW = 220, posterH = 330;
  static const double largeW = 280, largeH = 420;
  static const double wideW = 400, wideH = 225;
  static const double gap = 24;
  static const double focusScale = 1.08;
}

class TvText {
  TvText._();
  static TextStyle _inter(double size, FontWeight w, {Color color = AppColors.text, double? height}) =>
      GoogleFonts.inter(fontSize: size, fontWeight: w, color: color, height: height);

  static TextStyle get display => _inter(64, FontWeight.w800, height: 1.05);
  static TextStyle get h1 => _inter(40, FontWeight.w800);
  static TextStyle get h2 => _inter(30, FontWeight.w700);
  static TextStyle get rail => _inter(30, FontWeight.w700);
  static TextStyle get body => _inter(24, FontWeight.w400, color: AppColors.textMuted, height: 1.45);
  static TextStyle get bodyStrong => _inter(24, FontWeight.w600);
  static TextStyle get button => _inter(24, FontWeight.w700);
  static TextStyle get caption => _inter(20, FontWeight.w500, color: AppColors.textMuted);
  static TextStyle get nav => _inter(24, FontWeight.w600, color: AppColors.textMuted);
}

/// Lays the app out on a 1920×1080 canvas and scales it to the screen, so every
/// TV (720p, 1080p, 4K, any density) shows exactly the same layout.
class TvCanvas extends StatelessWidget {
  const TvCanvas({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return ColoredBox(
      color: AppColors.bg,
      child: FittedBox(
        fit: BoxFit.contain,
        child: SizedBox(
          width: TvSize.w,
          height: TvSize.h,
          child: MediaQuery(
            data: mq.copyWith(
              size: const Size(TvSize.w, TvSize.h),
              padding: EdgeInsets.zero,
              viewPadding: EdgeInsets.zero,
              viewInsets: EdgeInsets.zero,
              textScaler: TextScaler.noScaling,
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}
