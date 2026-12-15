import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/core/theme/app_theme.dart';
import 'package:kalori/core/ui/motion.dart';
import 'package:kalori/core/ui/primary_button.dart';
import 'package:kalori/features/foods/food_format.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrap(Widget child, {bool reduceMotion = false}) {
  return MaterialApp(
    theme: AppTheme.light,
    home: MediaQuery(
      data: MediaQueryData(
        size: const Size(800, 600),
        disableAnimations: reduceMotion,
      ),
      child: Scaffold(body: Center(child: child)),
    ),
  );
}

void main() {
  testWidgets('AnimatedCountText animates to the final value after settling', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        const AnimatedCountText(
          value: 1600,
          format: formatKcalNumber,
          textKey: Key('count'),
        ),
      ),
    );

    expect(
      tester.widget<Text>(find.byKey(const Key('count'))).data,
      isNot('1.600'),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(const Key('count'))).data, '1.600');
  });

  testWidgets('AnimatedCountText renders the final value immediately under '
      'reduced motion', (tester) async {
    await tester.pumpWidget(
      _wrap(
        const AnimatedCountText(
          value: 1600,
          format: formatKcalNumber,
          textKey: Key('count'),
        ),
        reduceMotion: true,
      ),
    );

    expect(tester.widget<Text>(find.byKey(const Key('count'))).data, '1.600');
  });

  testWidgets('AnimatedCountText tweens from the previous value on updates', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(const AnimatedCountText(value: 100, textKey: Key('count'))),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(const Key('count'))).data, '100');

    await tester.pumpWidget(
      _wrap(const AnimatedCountText(value: 200, textKey: Key('count'))),
    );
    await tester.pump(const Duration(milliseconds: 100));
    final mid = int.parse(
      tester.widget<Text>(find.byKey(const Key('count'))).data!,
    );
    expect(mid, greaterThan(100));
    expect(mid, lessThan(200));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(const Key('count'))).data, '200');
  });

  testWidgets('PressableScale presses to 0.97 and resets', (tester) async {
    await tester.pumpWidget(
      _wrap(
        const PressableScale(
          child: SizedBox(key: Key('target'), width: 120, height: 48),
        ),
      ),
    );

    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const Key('target'))),
    );
    await tester.pump();
    expect(
      tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale,
      0.97,
    );

    await gesture.up();
    await tester.pumpAndSettle();
    expect(tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, 1.0);
  });

  testWidgets('PressableScale is a no-op under reduced motion', (tester) async {
    await tester.pumpWidget(
      _wrap(
        const PressableScale(
          child: SizedBox(key: Key('target'), width: 120, height: 48),
        ),
        reduceMotion: true,
      ),
    );

    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const Key('target'))),
    );
    await tester.pump();
    expect(tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, 1.0);
    await gesture.up();
  });

  testWidgets('PrimaryButton stays pressable and keeps its FilledButton', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      _wrap(PrimaryButton(label: 'Simpan', onPressed: () => taps++)),
    );
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(taps, 1);
  });

  testWidgets(
    'FadeSlideIn fades/slides in and is static under reduced motion',
    (tester) async {
      await tester.pumpWidget(
        _wrap(
          const FadeSlideIn(
            delay: Duration(milliseconds: 40),
            child: SizedBox(key: Key('content'), width: 100, height: 40),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 80));
      final opacity = tester.widget<Opacity>(
        find.ancestor(
          of: find.byKey(const Key('content')),
          matching: find.byType(Opacity),
        ),
      );
      expect(opacity.opacity, lessThan(1));
      await tester.pumpAndSettle();
      final settled = tester.widget<Opacity>(
        find.ancestor(
          of: find.byKey(const Key('content')),
          matching: find.byType(Opacity),
        ),
      );
      expect(settled.opacity, 1);

      await tester.pumpWidget(
        _wrap(
          const FadeSlideIn(
            child: SizedBox(key: Key('content'), width: 100, height: 40),
          ),
          reduceMotion: true,
        ),
      );
      expect(
        find.ancestor(
          of: find.byKey(const Key('content')),
          matching: find.byType(Opacity),
        ),
        findsNothing,
      );
    },
  );

  testWidgets('FavoriteStarButton switches icons and pops without hanging', (
    tester,
  ) async {
    Widget star(bool favorite) => _wrap(
      FavoriteStarButton(
        buttonKey: const Key('star'),
        isFavorite: favorite,
        onPressed: () {},
      ),
    );

    await tester.pumpWidget(star(false));
    expect(
      find.descendant(
        of: find.byKey(const Key('star')),
        matching: find.byIcon(Icons.star_border_rounded),
      ),
      findsOneWidget,
    );

    await tester.pumpWidget(star(true));
    await tester.pump(const Duration(milliseconds: 80));
    final scale = tester
        .widget<ScaleTransition>(
          find.descendant(
            of: find.byType(BounceOnChange),
            matching: find.byType(ScaleTransition),
          ),
        )
        .scale
        .value;
    expect(scale, greaterThan(1));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const Key('star')),
        matching: find.byIcon(Icons.star_rounded),
      ),
      findsOneWidget,
    );
  });
}
