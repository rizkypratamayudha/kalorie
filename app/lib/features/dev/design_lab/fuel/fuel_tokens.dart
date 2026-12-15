import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// Design-lab-only tokens for visual direction "A — Fuel (bold editorial)".
///
/// This is an isolated prototype: production screens keep using `core/theme`
/// until the direction is approved. Nothing in `core/` imports this file.
enum FuelLabTheme {
  light,
  dark;

  static FuelLabTheme parse(String? raw) =>
      raw == 'dark' ? FuelLabTheme.dark : FuelLabTheme.light;
}

enum FuelLabScreen {
  home,
  search,
  portion;

  static FuelLabScreen parse(String? raw) => switch (raw) {
    'search' => FuelLabScreen.search,
    'portion' => FuelLabScreen.portion,
    _ => FuelLabScreen.home,
  };
}

/// Fuel palette. Light and dark are tuned as separate, intentional sets.
@immutable
class FuelPalette {
  const FuelPalette({
    required this.bg,
    required this.surface,
    required this.ink,
    required this.muted,
    required this.line,
    required this.lime,
    required this.onLime,
    required this.orange,
    required this.orangeText,
    required this.protein,
    required this.carb,
    required this.fat,
    required this.activePillBg,
    required this.activePillFg,
  });

  /// Screen background (bone / near-black).
  final Color bg;

  /// The single raised surface layer (stat tiles, portion sheet).
  final Color surface;

  /// Primary text and strong borders.
  final Color ink;

  /// Secondary text and captions.
  final Color muted;

  /// Hairlines, dividers, inactive tracks and outlines.
  final Color line;

  /// The one accent: primary CTA, active nav marker, progress fill.
  final Color lime;

  /// Ink used on lime. Stays dark in both themes.
  final Color onLime;

  /// Orange accent for the streak dot / warning graphics.
  final Color orange;

  /// Orange readable as text on [bg] / [surface] (AA contrast).
  final Color orangeText;

  final Color protein;
  final Color carb;
  final Color fat;

  /// Selected pill/chip fill and label. Light: ink + lime label.
  /// Dark: lime + dark label, so the selected state stays legible.
  final Color activePillBg;
  final Color activePillFg;

  static const FuelPalette light = FuelPalette(
    bg: Color(0xFFF3F0E8),
    surface: Color(0xFFFFFDF7),
    ink: Color(0xFF12110D),
    muted: Color(0xFF6B675C),
    line: Color(0xFFDED8C8),
    lime: Color(0xFFC6F24E),
    onLime: Color(0xFF12110D),
    orange: Color(0xFFFF5A1F),
    // #FF5A1F on the bone/surface background is only 3.1:1; text uses a
    // deeper burnt orange (5.1:1) while dots/graphics keep #FF5A1F.
    orangeText: Color(0xFFC2410C),
    protein: Color(0xFF3D7BFF),
    carb: Color(0xFFFFB020),
    fat: Color(0xFFA86BFF),
    activePillBg: Color(0xFF12110D),
    activePillFg: Color(0xFFC6F24E),
  );

  static const FuelPalette dark = FuelPalette(
    bg: Color(0xFF0D0C0A),
    surface: Color(0xFF17150F),
    ink: Color(0xFFF5F1E6),
    muted: Color(0xFF9B9688),
    line: Color(0xFF2A2720),
    lime: Color(0xFFC6F24E),
    onLime: Color(0xFF12110D),
    orange: Color(0xFFFF5A1F),
    orangeText: Color(0xFFFF5A1F),
    protein: Color(0xFF6BA5FF),
    carb: Color(0xFFFFC44D),
    fat: Color(0xFFB98CFF),
    activePillBg: Color(0xFFC6F24E),
    activePillFg: Color(0xFF12110D),
  );
}

/// Makes the active [FuelPalette] available to the lab subtree.
class FuelScope extends InheritedWidget {
  const FuelScope({super.key, required this.palette, required super.child});

  final FuelPalette palette;

  static FuelPalette of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<FuelScope>();
    assert(scope != null, 'FuelScope is missing above this widget.');
    return scope!.palette;
  }

  @override
  bool updateShouldNotify(FuelScope oldWidget) => palette != oldWidget.palette;
}

extension FuelScopeContext on BuildContext {
  FuelPalette get fuel => FuelScope.of(this);
}

/// Typography for the Fuel direction.
///
/// Display and numbers use Space Grotesk bold with tight tracking and tabular
/// figures; body, labels and buttons stay on Plus Jakarta Sans.
abstract final class FuelType {
  static const String display = 'SpaceGrotesk';
  static const String body = 'PlusJakartaSans';
  static const List<FontFeature> tabular = [FontFeature.tabularFigures()];

  /// Hero calories: 68/72, 700, tracking -2.
  static TextStyle hero(Color color) => TextStyle(
    fontFamily: display,
    fontSize: 68,
    height: 72 / 68,
    fontWeight: FontWeight.w700,
    letterSpacing: -2,
    color: color,
    fontFeatures: tabular,
  );

  /// Screen title: 32/36, 700.
  static TextStyle h1(Color color) => TextStyle(
    fontFamily: display,
    fontSize: 32,
    height: 36 / 32,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.8,
    color: color,
  );

  /// Stepper value: 44/48, 700.
  static TextStyle stepper(Color color) => TextStyle(
    fontFamily: display,
    fontSize: 44,
    height: 48 / 44,
    fontWeight: FontWeight.w700,
    letterSpacing: -1.2,
    color: color,
    fontFeatures: tabular,
  );

  /// Stat tile value: 28/32, 700.
  static TextStyle statValue(Color color) => TextStyle(
    fontFamily: display,
    fontSize: 28,
    height: 32 / 28,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.6,
    color: color,
    fontFeatures: tabular,
  );

  /// Row numbers (kcal, quick adds): 15/20, 700.
  static TextStyle number(Color color) => TextStyle(
    fontFamily: display,
    fontSize: 15,
    height: 20 / 15,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.1,
    color: color,
    fontFeatures: tabular,
  );

  /// Uppercase section label: 12/16, tracking 1.0.
  static TextStyle sectionLabel(Color color) => TextStyle(
    fontFamily: body,
    fontSize: 12,
    height: 16 / 12,
    fontWeight: FontWeight.w700,
    letterSpacing: 1,
    color: color,
  );

  static TextStyle title(Color color) => TextStyle(
    fontFamily: body,
    fontSize: 15,
    height: 20 / 15,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.1,
    color: color,
  );

  static TextStyle caption(Color color) => TextStyle(
    fontFamily: body,
    fontSize: 13,
    height: 18 / 13,
    fontWeight: FontWeight.w500,
    color: color,
  );

  static TextStyle micro(Color color) => TextStyle(
    fontFamily: body,
    fontSize: 12,
    height: 16 / 12,
    fontWeight: FontWeight.w500,
    color: color,
    fontFeatures: tabular,
  );

  static TextStyle pill(Color color) => TextStyle(
    fontFamily: body,
    fontSize: 13,
    height: 18 / 13,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.1,
    color: color,
  );
}

/// id-ID number formatting (thousands `.`, decimal `,`): `1.480`, `1,5`.
final NumberFormat _fuelThousands = NumberFormat.decimalPattern('id_ID');
final NumberFormat _fuelDecimal = NumberFormat('0.##', 'id_ID');

/// Calories without the unit (`1.480`, `504`).
String fuelKcal(num value) => _fuelThousands.format(value.round());

/// At-most-two-decimal quantity (`300`, `1,5`, `1,2`).
String fuelQty(num value) => _fuelDecimal.format(value);

/// Material theme for the lab, derived from the Fuel palette so stock widgets
/// (snackbars, text fields, ink feedback) stay on-palette.
ThemeData fuelThemeData(FuelPalette p, Brightness brightness) {
  final scheme = ColorScheme.fromSeed(seedColor: p.lime, brightness: brightness)
      .copyWith(
        primary: p.ink,
        onPrimary: p.bg,
        secondary: p.lime,
        onSecondary: p.onLime,
        surface: p.surface,
        onSurface: p.ink,
        outline: p.line,
      );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    fontFamily: FuelType.body,
    scaffoldBackgroundColor: p.bg,
    canvasColor: p.bg,
    splashFactory: InkRipple.splashFactory,
    hoverColor: p.ink.withValues(alpha: 0.04),
    focusColor: p.ink.withValues(alpha: 0.08),
    highlightColor: p.ink.withValues(alpha: 0.05),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: p.ink,
      selectionColor: p.lime.withValues(alpha: 0.45),
      selectionHandleColor: p.ink,
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: p.ink,
      elevation: 0,
      behavior: SnackBarBehavior.floating,
      insetPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      contentTextStyle: TextStyle(
        fontFamily: FuelType.body,
        fontSize: 13,
        height: 18 / 13,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.2,
        color: p.bg,
      ),
    ),
  );
}
