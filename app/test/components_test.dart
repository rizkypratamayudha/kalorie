import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/core/ui/calorie_ring.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('calorie ring shows remaining calories in Indonesian format', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(child: CalorieRing(consumed: 1480, target: 2100)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('620'), findsOneWidget);
    expect(find.text('1.480 / 2.100'), findsOneWidget);
  });
}
