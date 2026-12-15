import 'dart:ui' show PointerDeviceKind;

import 'package:material_ui/material_ui.dart';

/// App-wide scroll behaviour.
///
/// * Enables mouse, trackpad, touch and stylus drag-scrolling so desktop/web
///   users can drag lists and the diary directly.
/// * Suppresses the legacy glow overscroll indicator everywhere (returns the
///   child untouched) for the flat Fuel look.
///
/// Performance note: scroll smoothness was **not** profiled with DevTools or
/// the performance overlay in this environment. The structural measures that
/// accompany this behaviour are: `RepaintBoundary` around the Home hero, bento
/// and each meal section; `const` sub-widgets where possible; lazy
/// `ListView.builder` for search results; and cheap emoji thumbnails with
/// static image placeholders (network photos only for OFF products, with an
/// emoji error fallback).
class AppScrollBehavior extends MaterialScrollBehavior {
  const AppScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => const {
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
    PointerDeviceKind.trackpad,
    PointerDeviceKind.stylus,
    PointerDeviceKind.invertedStylus,
  };

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    // No glow and no stretch: keep overscroll subtle on every platform.
    return child;
  }
}
