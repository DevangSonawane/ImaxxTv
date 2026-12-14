import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

/// IMAXX TV design tokens: charcoal black surfaces + yellowish gold accents.
class AppColors {
  AppColors._();

  static const bg = Color(0xFF0F0F11);
  static const bgElevated = Color(0xFF17171A);
  static const surface = Color(0xFF1F1F23);
  static const surfaceHigh = Color(0xFF2A2A2F);
  static const stroke = Color(0x1AFFFFFF);
  static const strokeStrong = Color(0x33FFFFFF);

  static const gold = Color(0xFFF2C14E);
  static const goldLight = Color(0xFFFFE29A);
  static const goldDeep = Color(0xFFC08A1E);
  static const onGold = Color(0xFF1A1405);

  static const text = Color(0xFFF5F5F4);
  static const textMuted = Color(0xFFA6A6AC);
  static const textDim = Color(0xFF6C6C73);

  static const live = Color(0xFFE5484D);

  static const goldGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [goldLight, gold, goldDeep],
    stops: [0.0, 0.45, 1.0],
  );

  /// Accent for the second "Bites" world (micro-dramas) — warmer gold → ember.
  static const emberGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFFD86B), Color(0xFFFF8A3D), Color(0xFFE0355F)],
  );
  static const ember = Color(0xFFFF8A3D);
}

/// Spacing scale (dp), measured from Netflix's Android layout.
class Gap {
  Gap._();
  static const double xs = 4, s = 8, m = 12, l = 16, xl = 24, xxl = 32;
  static const double page = 16; // horizontal page padding
  static const double railGap = 8; // between posters
  static const double navHeight = 64;
  static const double navMargin = 20;
}

class AppText {
  AppText._();

  static TextStyle _inter(double size, FontWeight w,
          {Color color = AppColors.text, double? height, double ls = 0}) =>
      GoogleFonts.inter(
          fontSize: size,
          fontWeight: w,
          color: color,
          height: height,
          letterSpacing: ls);

  static TextStyle get display => _inter(28, FontWeight.w800, height: 1.1, ls: -0.5);
  static TextStyle get h1 => _inter(22, FontWeight.w800, ls: -0.3);
  static TextStyle get h2 => _inter(18, FontWeight.w700, ls: -0.2);
  static TextStyle get railTitle => _inter(17, FontWeight.w700, ls: -0.2);
  static TextStyle get body => _inter(14, FontWeight.w400, color: AppColors.textMuted, height: 1.45);
  static TextStyle get bodyStrong => _inter(14, FontWeight.w600);
  static TextStyle get button => _inter(15, FontWeight.w700);
  static TextStyle get chip => _inter(13.5, FontWeight.w600);
  static TextStyle get caption => _inter(12, FontWeight.w500, color: AppColors.textMuted);
  static TextStyle get label => _inter(10.5, FontWeight.w600, ls: 0.2);
  static TextStyle get brand =>
      GoogleFonts.inter(fontSize: 18, fontWeight: FontWeight.w900, letterSpacing: 1.2);
}

class AppTheme {
  AppTheme._();

  static ThemeData get dark {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: AppColors.bg,
      colorScheme: const ColorScheme.dark(
        primary: AppColors.gold,
        onPrimary: AppColors.onGold,
        secondary: AppColors.goldLight,
        surface: AppColors.surface,
        onSurface: AppColors.text,
      ),
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
    );
    return base.copyWith(
      textTheme: base.textTheme.apply(
        fontFamily: GoogleFonts.inter().fontFamily,
        bodyColor: AppColors.text,
        displayColor: AppColors.text,
      ),
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: CupertinoPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      }),
      textSelectionTheme: const TextSelectionThemeData(cursorColor: AppColors.gold),
    );
  }

  static const overlayStyle = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarIconBrightness: Brightness.light,
    systemNavigationBarContrastEnforced: false,
  );
}

/// iOS-style bounce everywhere: the smooth, "premium" feel of Netflix scrolling.
class PremiumScrollBehavior extends MaterialScrollBehavior {
  const PremiumScrollBehavior();
  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics());
  @override
  Widget buildOverscrollIndicator(context, child, details) => child;
}
