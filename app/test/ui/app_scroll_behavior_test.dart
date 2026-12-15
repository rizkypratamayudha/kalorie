import 'dart:ui' show PointerDeviceKind;

import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/core/ui/app_scroll_behavior.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('dragDevices includes touch, mouse, trackpad and stylus', () {
    const behavior = AppScrollBehavior();
    expect(
      behavior.dragDevices,
      containsAll(const [
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
      ]),
    );
  });

  testWidgets('suppresses the glow overscroll indicator and drag-scrolls', (
    tester,
  ) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          useMaterial3: true,
          pageTransitionsTheme: const PageTransitionsTheme(),
        ),
        scrollBehavior: const AppScrollBehavior(),
        home: Scaffold(
          body: ListView.builder(
            key: const Key('scroll-list'),
            controller: controller,
            physics: const AlwaysScrollableScrollPhysics(),
            itemCount: 40,
            itemBuilder: (context, index) =>
                SizedBox(height: 48, child: Text('Item $index')),
          ),
        ),
      ),
    );

    expect(find.byType(GlowingOverscrollIndicator), findsNothing);
    expect(
      find.descendant(
        of: find.byType(Scrollable),
        matching: find.byType(StretchingOverscrollIndicator),
      ),
      findsNothing,
    );

    // Mouse drag scrolls the list (dragDevices includes PointerDeviceKind.mouse).
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const Key('scroll-list'))),
      kind: PointerDeviceKind.mouse,
    );
    await gesture.moveBy(const Offset(0, -160));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(controller.offset, greaterThan(0));
  });
}
