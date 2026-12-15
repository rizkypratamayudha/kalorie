import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/core/theme/app_theme.dart';
import 'package:kalori/core/ui/food_thumbnail.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
    theme: AppTheme.light,
    home: Scaffold(body: Center(child: child)),
  );
}

void main() {
  group('foodEmojiFor', () {
    test('picks specific dish keywords before generic ingredients', () {
      expect(foodEmojiFor(name: 'Nasi goreng'), '🍛');
      expect(foodEmojiFor(name: 'Nasi putih'), '🍚');
      expect(foodEmojiFor(name: 'Mie goreng'), '🍜');
      expect(foodEmojiFor(name: 'Bakmi ayam'), '🍜');
      expect(foodEmojiFor(name: 'Soto ayam'), '🍲');
      expect(foodEmojiFor(name: 'Sate ayam'), '🍢');
      expect(foodEmojiFor(name: 'Bakso sapi'), '🍜');
      expect(foodEmojiFor(name: 'Bubur ayam'), '🥣');
      expect(foodEmojiFor(name: 'Roti tawar'), '🍞');
      expect(foodEmojiFor(name: 'Telur rebus'), '🥚');
      expect(foodEmojiFor(name: 'Ayam goreng'), '🍗');
      expect(foodEmojiFor(name: 'Ikan bakar'), '🐟');
      expect(foodEmojiFor(name: 'Tahu isi'), '🫘');
      expect(foodEmojiFor(name: 'Tempe goreng'), '🧆');
      expect(foodEmojiFor(name: 'Sayur asem'), '🥬');
      expect(foodEmojiFor(name: 'Pisang goreng'), '🍌');
      expect(foodEmojiFor(name: 'Pisang ambon'), '🍌');
      expect(foodEmojiFor(name: 'Apel merah'), '🍎');
      expect(foodEmojiFor(name: 'Susu UHT'), '🥛');
      expect(foodEmojiFor(name: 'Kopi susu'), '☕');
      expect(foodEmojiFor(name: 'Kerupuk udang'), '🍘');
      expect(foodEmojiFor(name: 'Kue kering'), '🍪');
    });

    test('protein keywords win over the generic rice keyword', () {
      // "Ikan Teri nasi" is a fish, not a bowl of rice.
      expect(
        foodEmojiFor(
          category: 'Serealia',
          name: 'Ikan Teri nasi, kering, mentah',
        ),
        '🐟',
      );
      expect(foodEmojiFor(name: 'Nasi ayam'), '🍛');
      expect(foodEmojiFor(name: 'Nasi putih'), '🍚');
      expect(foodEmojiFor(name: 'Ketupat'), '🍚');
    });

    test('falls back to the 13 TKPI categories then generic plate', () {
      expect(foodEmojiFor(category: 'Serealia', name: 'Xyz'), '🍚');
      expect(foodEmojiFor(category: 'Umbi Berpati', name: 'Xyz'), '🥔');
      expect(foodEmojiFor(category: 'Kacang-Kacangan', name: 'Xyz'), '🫘');
      expect(foodEmojiFor(category: 'Sayuran', name: 'Xyz'), '🥬');
      expect(foodEmojiFor(category: 'Buah', name: 'Xyz'), '🍎');
      expect(foodEmojiFor(category: 'Daging', name: 'Xyz'), '🥩');
      expect(
        foodEmojiFor(category: 'Ikan/Kerang/Udang dll', name: 'Xyz'),
        '🐟',
      );
      expect(foodEmojiFor(category: 'Telur', name: 'Xyz'), '🥚');
      expect(foodEmojiFor(category: 'Susu', name: 'Xyz'), '🥛');
      expect(foodEmojiFor(category: 'Minyak/Lemak', name: 'Xyz'), '🧈');
      expect(foodEmojiFor(category: 'Bumbu', name: 'Xyz'), '🧂');
      expect(foodEmojiFor(category: 'Konfeksioneri', name: 'Xyz'), '🍪');
      expect(foodEmojiFor(category: 'Minuman Non Alkohol', name: 'Xyz'), '🥤');
      expect(foodEmojiFor(name: 'Xyz'), '🍽️');
    });

    test('tint is deterministic per category', () {
      expect(
        foodTintFor(category: 'Sayuran', name: 'Bayam'),
        foodTintFor(category: 'Sayuran', name: 'Kangkung'),
      );
      expect(
        foodTintFor(name: 'Apel'),
        foodTintFor(category: null, name: 'Apel'),
      );
    });
  });

  group('FoodThumbnail', () {
    testWidgets('renders an emoji tile, size and semantics label', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _wrap(const FoodThumbnail(name: 'Xyz', category: 'Sayuran', size: 48)),
      );

      expect(find.text('🥬'), findsOneWidget);
      expect(find.bySemanticsLabel('Gambar Xyz'), findsOneWidget);
      expect(tester.getSize(find.byType(FoodThumbnail)), const Size(48, 48));
      handle.dispose();
    });

    testWidgets('falls back to generic plate without name or category match', (
      tester,
    ) async {
      await tester.pumpWidget(_wrap(const FoodThumbnail(name: 'Xyz')));
      expect(find.text('🍽️'), findsOneWidget);
    });

    testWidgets('network photo error falls back to the emoji tile', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          const FoodThumbnail(
            name: 'Nasi goreng',
            imageUrl: 'https://example.invalid/missing.jpg',
            size: 48,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('🍛'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('non-https photo URLs are ignored without a network load', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          const FoodThumbnail(
            name: 'Nasi goreng',
            imageUrl: 'http://example.com/insecure.jpg',
          ),
        ),
      );
      expect(find.text('🍛'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    });
  });
}
