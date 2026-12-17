import 'package:material_ui/material_ui.dart';

import 'app_tokens.dart';
import 'app_typography.dart';

abstract final class AppTheme {
  static ThemeData get light => _build(Brightness.light);
  static ThemeData get dark => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final palette = isDark ? AppPalette.dark : AppPalette.light;

    final scheme = _colorScheme(palette, brightness);
    final textTheme = AppTypography.textTheme(palette);
    final ink = palette.textPrimary;
    final snackText = isDark ? palette.textPrimary : palette.surface;

    final labelStyle = TextStyle(
      fontFamily: AppTypography.fontFamily,
      fontSize: 13,
      height: 18 / 13,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.1,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      fontFamily: AppTypography.fontFamily,
      textTheme: textTheme,
      scaffoldBackgroundColor: palette.background,
      canvasColor: palette.background,
      visualDensity: VisualDensity.standard,
      splashFactory: InkRipple.splashFactory,
      hoverColor: ink.withValues(alpha: 0.04),
      focusColor: ink.withValues(alpha: 0.08),
      highlightColor: ink.withValues(alpha: 0.05),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: ink,
        selectionColor: palette.primary.withValues(alpha: isDark ? 0.35 : 0.45),
        selectionHandleColor: ink,
      ),
      iconTheme: IconThemeData(color: ink),
      extensions: [palette],
      appBarTheme: AppBarTheme(
        backgroundColor: palette.background,
        foregroundColor: ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: AppTypography.displayFontFamily,
          fontSize: 24,
          height: 28 / 24,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.6,
          color: ink,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 52),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          backgroundColor: palette.primary,
          foregroundColor: palette.onPrimary,
          disabledBackgroundColor: palette.outline,
          disabledForegroundColor: palette.textSecondary,
          side: BorderSide(
            color: palette.borderStrong,
            width: AppBorderWidth.regular,
          ),
          textStyle: labelStyle,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 48),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          backgroundColor: palette.surface,
          foregroundColor: palette.textPrimary,
          disabledForegroundColor: palette.textSecondary.withValues(
            alpha: 0.55,
          ),
          side: BorderSide(
            color: palette.borderStrong,
            width: AppBorderWidth.regular,
          ),
          textStyle: labelStyle.copyWith(
            fontSize: 14,
            height: 20 / 14,
            letterSpacing: 0,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          foregroundColor: ink,
          disabledForegroundColor: palette.textSecondary.withValues(
            alpha: 0.55,
          ),
          textStyle: labelStyle.copyWith(
            fontSize: 14,
            height: 20 / 14,
            letterSpacing: 0,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          side: WidgetStatePropertyAll(
            BorderSide(
              color: palette.borderStrong,
              width: AppBorderWidth.regular,
            ),
          ),
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) return palette.surface;
            if (states.contains(WidgetState.selected)) {
              return isDark ? palette.primary : palette.textPrimary;
            }
            return palette.surface;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return palette.textSecondary.withValues(alpha: 0.55);
            }
            if (states.contains(WidgetState.selected)) {
              return isDark ? palette.onPrimary : palette.primary;
            }
            return palette.textPrimary;
          }),
          overlayColor: WidgetStateProperty.resolveWith((states) {
            if (!states.contains(WidgetState.pressed)) return null;
            if (states.contains(WidgetState.selected)) {
              return (isDark ? palette.onPrimary : palette.primary).withValues(
                alpha: 0.12,
              );
            }
            return palette.textPrimary.withValues(alpha: 0.08);
          }),
          textStyle: WidgetStatePropertyAll(
            labelStyle.copyWith(
              fontSize: 14,
              height: 20 / 14,
              letterSpacing: 0,
            ),
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: palette.surface,
        selectedColor: isDark ? palette.primary : palette.textPrimary,
        disabledColor: palette.surface,
        showCheckmark: false,
        checkmarkColor: isDark ? palette.onPrimary : palette.primary,
        side: BorderSide(color: palette.border, width: AppBorderWidth.thin),
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
        labelPadding: const EdgeInsets.symmetric(horizontal: 4),
        labelStyle: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: 13,
          height: 18 / 13,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.1,
          color: WidgetStateColor.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return palette.textSecondary.withValues(alpha: 0.55);
            }
            if (states.contains(WidgetState.selected)) {
              return isDark ? palette.onPrimary : palette.primary;
            }
            return palette.textPrimary;
          }),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: palette.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        hintStyle: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: 15,
          color: palette.textSecondary,
        ),
        labelStyle: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: 14,
          color: palette.textSecondary,
        ),
        floatingLabelStyle: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: ink,
        ),
        prefixIconColor: palette.textSecondary,
        suffixIconColor: palette.textSecondary,
        border: _inputBorder(palette.border, AppBorderWidth.thin),
        enabledBorder: _inputBorder(palette.border, AppBorderWidth.thin),
        focusedBorder: _inputBorder(palette.borderStrong, AppBorderWidth.thick),
        errorBorder: _inputBorder(palette.danger, AppBorderWidth.regular),
        focusedErrorBorder: _inputBorder(palette.danger, AppBorderWidth.thick),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: isDark ? palette.surface : ink,
        contentTextStyle: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: 13,
          height: 18 / 13,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.2,
          color: snackText,
        ),
        actionTextColor: palette.primary,
        elevation: 0,
        behavior: SnackBarBehavior.floating,
        insetPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: isDark ? palette.borderStrong : palette.primary,
            width: AppBorderWidth.regular,
          ),
        ),
      ),
      dividerTheme: DividerThemeData(color: palette.outline, thickness: 1),
      dialogTheme: DialogThemeData(
        backgroundColor: palette.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: palette.borderStrong,
            width: AppBorderWidth.regular,
          ),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: palette.surface,
        modalBackgroundColor: palette.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          side: BorderSide(
            color: palette.borderStrong,
            width: AppBorderWidth.regular,
          ),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: palette.surface,
        indicatorColor: palette.primaryContainer,
        elevation: 0,
        labelTextStyle: WidgetStatePropertyAll(textTheme.labelMedium),
      ),
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {
          for (final platform in TargetPlatform.values)
            platform: const FuelPageTransitionsBuilder(),
        },
      ),
    );
  }

  static ColorScheme _colorScheme(AppPalette p, Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final surface = p.surface;
    Color blend(Color color, double alpha) =>
        Color.alphaBlend(color.withValues(alpha: alpha), surface);

    final base = ColorScheme(
      brightness: brightness,
      primary: p.primary,
      onPrimary: p.onPrimary,
      secondary: p.accent,
      onSecondary: p.onPrimary,
      error: p.danger,
      onError: isDark ? p.onPrimary : Colors.white,
      surface: p.surface,
      onSurface: p.textPrimary,
    );

    return base.copyWith(
      primaryContainer: p.primaryContainer,
      onPrimaryContainer: isDark ? p.textPrimary : p.onPrimary,
      secondaryContainer: blend(p.accent, isDark ? 0.22 : 0.14),
      onSecondaryContainer: p.textPrimary,
      tertiary: p.protein,
      onTertiary: isDark ? p.onPrimary : Colors.white,
      tertiaryContainer: blend(p.protein, isDark ? 0.22 : 0.14),
      onTertiaryContainer: p.textPrimary,
      errorContainer: blend(p.danger, isDark ? 0.22 : 0.12),
      onErrorContainer: p.textPrimary,
      surfaceDim: isDark ? const Color(0xFF0D0C0A) : const Color(0xFFE8E4D8),
      surfaceBright: isDark ? const Color(0xFF221F18) : const Color(0xFFFFFDF7),
      surfaceContainerLowest: isDark
          ? const Color(0xFF0D0C0A)
          : const Color(0xFFFFFDF7),
      surfaceContainerLow: isDark
          ? const Color(0xFF13110D)
          : const Color(0xFFFBF8F0),
      surfaceContainer: isDark
          ? const Color(0xFF1B1912)
          : const Color(0xFFF7F4EB),
      surfaceContainerHigh: isDark
          ? const Color(0xFF211E16)
          : const Color(0xFFF1EDE2),
      surfaceContainerHighest: isDark
          ? const Color(0xFF28241B)
          : const Color(0xFFEBE7DA),
      onSurfaceVariant: p.textSecondary,
      outline: p.outline,
      outlineVariant: p.outline,
      shadow: const Color(0xFF000000),
      scrim: const Color(0xFF000000),
      inverseSurface: isDark
          ? const Color(0xFFF5F1E6)
          : const Color(0xFF12110D),
      onInverseSurface: isDark
          ? const Color(0xFF12110D)
          : const Color(0xFFFFFDF7),
      inversePrimary: isDark ? const Color(0xFF12110D) : p.primary,
      surfaceTint: Colors.transparent,
    );
  }

  static OutlineInputBorder _inputBorder(Color color, double width) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: color, width: width),
    );
  }
}

/// Fuel page transition: ~220 ms fade + slight slide/scale on every platform,
/// bypassed entirely when the platform asks for reduced motion.
class FuelPageTransitionsBuilder extends PageTransitionsBuilder {
  const FuelPageTransitionsBuilder();

  @override
  Duration get transitionDuration => const Duration(milliseconds: 220);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 180);

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final curved = animation.drive(CurveTween(curve: Curves.easeOutCubic));
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: curved.drive(
          Tween<Offset>(begin: const Offset(0, 0.025), end: Offset.zero),
        ),
        child: ScaleTransition(
          scale: curved.drive(Tween<double>(begin: 0.985, end: 1)),
          child: child,
        ),
      ),
    );
  }
}
