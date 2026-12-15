import 'package:material_ui/material_ui.dart';

import 'app_tokens.dart';

/// Fuel typography: Space Grotesk bold for display, titles and numbers;
/// Plus Jakarta Sans for body, labels and buttons.
abstract final class AppTypography {
  static const String fontFamily = 'PlusJakartaSans';
  static const String displayFontFamily = 'SpaceGrotesk';

  static const List<FontFeature> tabularFigures = [
    FontFeature.tabularFigures(),
  ];

  /// Hero number (remaining calories): 60/64, 700, tight tracking, tabular.
  /// Compact so the hero, gauge, bento and first meals fit on one screen.
  static TextStyle heroStyle(Color color) => TextStyle(
    fontFamily: displayFontFamily,
    fontSize: 60,
    height: 64 / 60,
    fontWeight: FontWeight.w700,
    letterSpacing: -1.8,
    color: color,
    fontFeatures: tabularFigures,
  );

  /// Screen title: 32/36, 700, tight tracking.
  static TextStyle h1Style(Color color) => TextStyle(
    fontFamily: displayFontFamily,
    fontSize: 32,
    height: 36 / 32,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.8,
    color: color,
  );

  /// Stat tile value: 24/28, 700, tabular.
  static TextStyle statValueStyle(Color color) => TextStyle(
    fontFamily: displayFontFamily,
    fontSize: 24,
    height: 28 / 24,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.5,
    color: color,
    fontFeatures: tabularFigures,
  );

  /// Row numbers (kcal, quantities): 15/20, 700, tabular.
  static TextStyle numberStyle(Color color) => TextStyle(
    fontFamily: displayFontFamily,
    fontSize: 15,
    height: 20 / 15,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.1,
    color: color,
    fontFeatures: tabularFigures,
  );

  /// Uppercase section label: 12/16, 700, tracking 1.0.
  static TextStyle sectionLabelStyle(Color color) => TextStyle(
    fontFamily: fontFamily,
    fontSize: 12,
    height: 16 / 12,
    fontWeight: FontWeight.w700,
    letterSpacing: 1,
    color: color,
  );

  static TextTheme textTheme(AppPalette palette) {
    return TextTheme(
      displaySmall: TextStyle(
        fontFamily: displayFontFamily,
        fontSize: 36,
        height: 40 / 36,
        fontWeight: FontWeight.w700,
        letterSpacing: -1,
        color: palette.textPrimary,
      ),
      headlineSmall: TextStyle(
        fontFamily: displayFontFamily,
        fontSize: 28,
        height: 32 / 28,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.8,
        color: palette.textPrimary,
      ),
      titleLarge: TextStyle(
        fontFamily: displayFontFamily,
        fontSize: 22,
        height: 26 / 22,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.5,
        color: palette.textPrimary,
      ),
      titleMedium: TextStyle(
        fontFamily: displayFontFamily,
        fontSize: 16,
        height: 20 / 16,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
        color: palette.textPrimary,
      ),
      bodyMedium: TextStyle(
        fontFamily: fontFamily,
        fontSize: 15,
        height: 22 / 15,
        fontWeight: FontWeight.w400,
        color: palette.textPrimary,
      ),
      bodySmall: TextStyle(
        fontFamily: fontFamily,
        fontSize: 12,
        height: 16 / 12,
        fontWeight: FontWeight.w500,
        color: palette.textSecondary,
      ),
      labelLarge: TextStyle(
        fontFamily: fontFamily,
        fontSize: 14,
        height: 20 / 14,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.1,
        color: palette.textPrimary,
      ),
      labelMedium: TextStyle(
        fontFamily: fontFamily,
        fontSize: 12,
        height: 16 / 12,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.2,
        color: palette.textSecondary,
      ),
    );
  }
}
