import 'package:material_ui/material_ui.dart';

abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
}

abstract final class AppRadius {
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double pill = 999;
}

abstract final class AppBorderWidth {
  static const double thin = 1.5;
  static const double regular = 2.0;
  static const double thick = 2.5;
}

abstract final class AppElevation {
  static const double none = 0.0;
  static const double sm = 2.0;
  static const double md = 4.0;
  static const double lg = 6.0;
}

abstract final class AppDuration {
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration normal = Duration(milliseconds: 250);
}

@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.primary,
    required this.onPrimary,
    required this.primaryText,
    required this.primaryContainer,
    required this.accent,
    required this.background,
    required this.surface,
    required this.outline,
    required this.border,
    required this.borderStrong,
    required this.shadow,
    required this.textPrimary,
    required this.textSecondary,
    required this.success,
    required this.warning,
    required this.danger,
    required this.protein,
    required this.carb,
    required this.fat,
  });

  /// Lime accent used for fills, gauges, active pills and the CTA.
  final Color primary;
  final Color onPrimary;

  /// Lime-safe foreground for text and icons on light/bone backgrounds.
  /// Light: near-black ink; dark: lime.
  final Color primaryText;
  final Color primaryContainer;
  final Color accent;
  final Color background;
  final Color surface;
  final Color outline;

  /// Neo-Brutalist crisp structural borders and zero-blur offset shadow color.
  final Color border;
  final Color borderStrong;
  final Color shadow;

  final Color textPrimary;
  final Color textSecondary;
  final Color success;
  final Color warning;
  final Color danger;
  final Color protein;
  final Color carb;
  final Color fat;

  // Visual direction "Neo-Brutalist Fuel": bone background, warm surface,
  // crisp ink borders, zero-blur hard shadows, and acid lime as the one accent.
  static const AppPalette light = AppPalette(
    primary: Color(0xFFC6F24E),
    onPrimary: Color(0xFF12110D),
    primaryText: Color(0xFF12110D),
    primaryContainer: Color(0xFFE9F9B8),
    accent: Color(0xFFFF5A1F),
    background: Color(0xFFF3F0E8),
    surface: Color(0xFFFFFDF7),
    outline: Color(0xFFDED8C8),
    border: Color(0xFF12110D),
    borderStrong: Color(0xFF12110D),
    shadow: Color(0xFF12110D),
    textPrimary: Color(0xFF12110D),
    textSecondary: Color(0xFF6B675C),
    success: Color(0xFF1F8A4C),
    warning: Color(0xFFC2410C),
    danger: Color(0xFFB3261E),
    protein: Color(0xFF3D7BFF),
    carb: Color(0xFFFFB020),
    fat: Color(0xFFA86BFF),
  );

  static const AppPalette dark = AppPalette(
    primary: Color(0xFFC6F24E),
    onPrimary: Color(0xFF12110D),
    primaryText: Color(0xFFC6F24E),
    primaryContainer: Color(0xFF2A3316),
    accent: Color(0xFFFF5A1F),
    background: Color(0xFF0D0C0A),
    surface: Color(0xFF17150F),
    outline: Color(0xFF2A2720),
    border: Color(0xFF3E3A2F),
    borderStrong: Color(0xFFF5F1E6),
    shadow: Color(0xFF2D2A20),
    textPrimary: Color(0xFFF5F1E6),
    textSecondary: Color(0xFF9B9688),
    success: Color(0xFF4ADE80),
    warning: Color(0xFFFFB020),
    danger: Color(0xFFF87171),
    protein: Color(0xFF6BA5FF),
    carb: Color(0xFFFFC44D),
    fat: Color(0xFFB98CFF),
  );

  @override
  AppPalette copyWith({
    Color? primary,
    Color? onPrimary,
    Color? primaryText,
    Color? primaryContainer,
    Color? accent,
    Color? background,
    Color? surface,
    Color? outline,
    Color? border,
    Color? borderStrong,
    Color? shadow,
    Color? textPrimary,
    Color? textSecondary,
    Color? success,
    Color? warning,
    Color? danger,
    Color? protein,
    Color? carb,
    Color? fat,
  }) {
    return AppPalette(
      primary: primary ?? this.primary,
      onPrimary: onPrimary ?? this.onPrimary,
      primaryText: primaryText ?? this.primaryText,
      primaryContainer: primaryContainer ?? this.primaryContainer,
      accent: accent ?? this.accent,
      background: background ?? this.background,
      surface: surface ?? this.surface,
      outline: outline ?? this.outline,
      border: border ?? this.border,
      borderStrong: borderStrong ?? this.borderStrong,
      shadow: shadow ?? this.shadow,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      danger: danger ?? this.danger,
      protein: protein ?? this.protein,
      carb: carb ?? this.carb,
      fat: fat ?? this.fat,
    );
  }

  @override
  AppPalette lerp(AppPalette? other, double t) {
    if (other == null) {
      return this;
    }
    return AppPalette(
      primary: Color.lerp(primary, other.primary, t)!,
      onPrimary: Color.lerp(onPrimary, other.onPrimary, t)!,
      primaryText: Color.lerp(primaryText, other.primaryText, t)!,
      primaryContainer: Color.lerp(
        primaryContainer,
        other.primaryContainer,
        t,
      )!,
      accent: Color.lerp(accent, other.accent, t)!,
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      outline: Color.lerp(outline, other.outline, t)!,
      border: Color.lerp(border, other.border, t)!,
      borderStrong: Color.lerp(borderStrong, other.borderStrong, t)!,
      shadow: Color.lerp(shadow, other.shadow, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      protein: Color.lerp(protein, other.protein, t)!,
      carb: Color.lerp(carb, other.carb, t)!,
      fat: Color.lerp(fat, other.fat, t)!,
    );
  }
}

extension AppPaletteContext on BuildContext {
  AppPalette get palette =>
      Theme.of(this).extension<AppPalette>() ?? AppPalette.light;
}
