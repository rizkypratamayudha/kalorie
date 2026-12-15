import 'package:material_ui/material_ui.dart';

import 'fuel_home_screen.dart';
import 'fuel_portion_screen.dart';
import 'fuel_search_screen.dart';
import 'fuel_tokens.dart';
import 'fuel_widgets.dart';

/// Isolated design lab for visual direction "A — Fuel (bold editorial)".
///
/// Deep link: `/dev/designlab/fuel?screen=home|search|portion&theme=light|dark`
/// (defaults: `home`, `light`). The slim lab bar at the top lets a reviewer
/// switch screens and theme without editing the URL. Nothing here touches the
/// production screens, theme, providers or database.
class FuelDesignLabPage extends StatefulWidget {
  const FuelDesignLabPage({
    super.key,
    this.initialScreen = FuelLabScreen.home,
    this.initialTheme = FuelLabTheme.light,
  });

  final FuelLabScreen initialScreen;
  final FuelLabTheme initialTheme;

  @override
  State<FuelDesignLabPage> createState() => _FuelDesignLabPageState();
}

class _FuelDesignLabPageState extends State<FuelDesignLabPage> {
  late FuelLabScreen _screen = widget.initialScreen;
  late FuelLabTheme _theme = widget.initialTheme;

  @override
  void didUpdateWidget(FuelDesignLabPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Keep deep links working when the router rebuilds the page with new
    // query parameters (e.g. /dev/designlab/fuel?screen=search&theme=dark).
    if (oldWidget.initialScreen != widget.initialScreen) {
      _screen = widget.initialScreen;
    }
    if (oldWidget.initialTheme != widget.initialTheme) {
      _theme = widget.initialTheme;
    }
  }

  void _selectScreen(FuelLabScreen screen) {
    if (screen == _screen) return;
    setState(() => _screen = screen);
  }

  void _selectTheme(FuelLabTheme theme) {
    if (theme == _theme) return;
    setState(() => _theme = theme);
  }

  @override
  Widget build(BuildContext context) {
    final palette = _theme == FuelLabTheme.dark
        ? FuelPalette.dark
        : FuelPalette.light;
    final brightness = _theme == FuelLabTheme.dark
        ? Brightness.dark
        : Brightness.light;
    // On wide screens the 430px column gets a hairline frame so it still reads
    // as a phone-sized canvas on desktop.
    final framed = MediaQuery.sizeOf(context).width > 460;

    return Theme(
      data: fuelThemeData(palette, brightness),
      child: FuelScope(
        palette: palette,
        child: ColoredBox(
          color: palette.bg,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 430),
              child: Container(
                decoration: framed
                    ? BoxDecoration(
                        border: Border.symmetric(
                          vertical: BorderSide(color: palette.line),
                        ),
                      )
                    : null,
                child: ScaffoldMessenger(
                  child: Builder(
                    builder: (context) {
                      return Scaffold(
                        key: const Key('fuel-lab-scaffold'),
                        backgroundColor: palette.bg,
                        bottomNavigationBar: _screen == FuelLabScreen.home
                            ? FuelBottomNav(
                                onAdd: () =>
                                    _selectScreen(FuelLabScreen.search),
                                onInactiveTap: () =>
                                    showFuelPrototypeSnack(context),
                              )
                            : null,
                        body: Column(
                          children: [
                            SafeArea(
                              bottom: false,
                              child: _LabBar(
                                screen: _screen,
                                theme: _theme,
                                onScreen: _selectScreen,
                                onTheme: _selectTheme,
                              ),
                            ),
                            Expanded(
                              child: switch (_screen) {
                                FuelLabScreen.home => FuelHomeScreen(
                                  onOpenSearch: () =>
                                      _selectScreen(FuelLabScreen.search),
                                ),
                                FuelLabScreen.search => FuelSearchScreen(
                                  onBack: () =>
                                      _selectScreen(FuelLabScreen.home),
                                ),
                                FuelLabScreen.portion => FuelPortionScreen(
                                  onClose: () =>
                                      _selectScreen(FuelLabScreen.home),
                                ),
                              },
                            ),
                          ],
                        ),
                      );
                    },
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

/// Slim lab-only control strip: screen tabs + light/dark segmented control.
/// Fixed at 1.0 text scale because it is reviewer chrome, not product UI.
class _LabBar extends StatelessWidget {
  const _LabBar({
    required this.screen,
    required this.theme,
    required this.onScreen,
    required this.onTheme,
  });

  final FuelLabScreen screen;
  final FuelLabTheme theme;
  final ValueChanged<FuelLabScreen> onScreen;
  final ValueChanged<FuelLabTheme> onTheme;

  @override
  Widget build(BuildContext context) {
    final p = context.fuel;
    return Container(
      decoration: BoxDecoration(
        color: p.bg,
        border: Border(bottom: BorderSide(color: p.line)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 6),
      child: MediaQuery.withClampedTextScaling(
        minScaleFactor: 1,
        maxScaleFactor: 1,
        child: SizedBox(
          height: 40,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final showLabel = constraints.maxWidth >= 360;
              return Row(
                children: [
                  if (showLabel) ...[
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: p.lime,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'A · FUEL',
                      style: TextStyle(
                        fontFamily: FuelType.display,
                        fontSize: 12,
                        height: 16 / 12,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.2,
                        color: p.ink,
                      ),
                    ),
                  ],
                  const Spacer(),
                  _LabSegmented<FuelLabScreen>(
                    options: const [
                      _LabOption(
                        FuelLabScreen.home,
                        'Hari Ini',
                        Key('lab-tab-home'),
                      ),
                      _LabOption(
                        FuelLabScreen.search,
                        'Cari',
                        Key('lab-tab-search'),
                      ),
                      _LabOption(
                        FuelLabScreen.portion,
                        'Porsi',
                        Key('lab-tab-portion'),
                      ),
                    ],
                    selected: screen,
                    onSelected: onScreen,
                  ),
                  const SizedBox(width: 6),
                  _LabSegmented<FuelLabTheme>(
                    options: const [
                      _LabOption(
                        FuelLabTheme.light,
                        'Terang',
                        Key('lab-tab-light'),
                      ),
                      _LabOption(
                        FuelLabTheme.dark,
                        'Gelap',
                        Key('lab-tab-dark'),
                      ),
                    ],
                    selected: theme,
                    onSelected: onTheme,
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

class _LabOption<T> {
  const _LabOption(this.value, this.label, this.key);

  final T value;
  final String label;
  final Key key;
}

class _LabSegmented<T> extends StatelessWidget {
  const _LabSegmented({
    required this.options,
    required this.selected,
    required this.onSelected,
  });

  final List<_LabOption<T>> options;
  final T selected;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final p = context.fuel;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: p.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final option in options)
            Semantics(
              button: true,
              selected: option.value == selected,
              child: Material(
                key: option.key,
                color: option.value == selected ? p.ink : Colors.transparent,
                shape: const StadiumBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => onSelected(option.value),
                  customBorder: const StadiumBorder(),
                  child: Container(
                    height: 32,
                    padding: const EdgeInsets.symmetric(horizontal: 9),
                    alignment: Alignment.center,
                    child: Text(
                      option.label,
                      maxLines: 1,
                      style: TextStyle(
                        fontFamily: FuelType.body,
                        fontSize: 11,
                        height: 16 / 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.1,
                        color: option.value == selected ? p.bg : p.muted,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
