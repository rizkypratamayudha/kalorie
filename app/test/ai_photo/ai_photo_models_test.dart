import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/features/ai_photo/ai_photo_models.dart';

void main() {
  test('AiFoodMatch parses https image_url only', () {
    final matched = AiFoodMatch.fromJson({
      'id': 'food-1',
      'name': 'Nasi putih',
      'kcal_100g': 130,
      'source': 'off',
      'image_url': 'https://images.openfoodfacts.org/rice.jpg',
    }, fallbackName: 'nasi');
    expect(matched.imageUrl, 'https://images.openfoodfacts.org/rice.jpg');
    expect(matched.toFoodItem().imageUrl, matched.imageUrl);
    expect(
      matched.toCompanion().imageUrl.value,
      'https://images.openfoodfacts.org/rice.jpg',
    );

    final insecure = AiFoodMatch.fromJson({
      'id': 'food-2',
      'name': 'Nasi putih',
      'kcal_100g': 130,
      'source': 'off',
      'image_url': 'http://images.openfoodfacts.org/rice.jpg',
    }, fallbackName: 'nasi');
    expect(insecure.imageUrl, isNull);
  });

  test('AiCandidate.fromJson parses per-100g estimate when match is null', () {
    final candidate = AiCandidate.fromJson({
      'name': 'sambal tempe',
      'portion_g': 40,
      'confidence': 0.55,
      'match': null,
      'estimate': {
        'kcal_100g': 250,
        'protein_100g': '12,5',
        'carb_100g': 20,
        'fat_100g': 14,
      },
    });

    expect(candidate.match, isNull);
    expect(candidate.estimate, isNotNull);
    expect(candidate.estimate!.kcal100g, 250);
    expect(candidate.estimate!.protein100g, 12.5);
    expect(candidate.estimate!.carb100g, 20);
    expect(candidate.estimate!.fat100g, 14);
    expect(candidate.isMatched, isFalse);
    expect(candidate.isEstimated, isTrue);
    expect(candidate.canAdd, isTrue);
  });

  test('AiCandidate.fromJson treats missing, null or fully invalid estimate as null', () {
    for (final raw in [
      null,
      'bukan map',
      <String, dynamic>{},
      {
        'kcal_100g': 'x',
        'protein_100g': null,
        'carb_100g': '',
        'fat_100g': false,
      },
    ]) {
      final candidate = AiCandidate.fromJson({
        'name': 'sambal tempe',
        'portion_g': 40,
        'confidence': 0.55,
        'match': null,
        'estimate': ?raw,
      });
      expect(candidate.estimate, isNull, reason: 'estimate: $raw');
      expect(candidate.isEstimated, isFalse);
      expect(candidate.canAdd, isFalse);
    }

    final withExplicitNull = AiCandidate.fromJson({
      'name': 'sambal tempe',
      'portion_g': 40,
      'confidence': 0.55,
      'match': null,
      'estimate': null,
    });
    expect(withExplicitNull.estimate, isNull);
  });

  test('AiCandidate.fromJson falls back missing estimate fields to 0 and clamps negatives', () {
    final partial = AiCandidate.fromJson({
      'name': 'sambal tempe',
      'portion_g': 40,
      'confidence': 0.55,
      'match': null,
      'estimate': {'kcal_100g': 250, 'protein_100g': -3},
    });
    expect(partial.estimate, isNotNull);
    expect(partial.estimate!.kcal100g, 250);
    expect(partial.estimate!.protein100g, 0);
    expect(partial.estimate!.carb100g, 0);
    expect(partial.estimate!.fat100g, 0);
    expect(partial.canAdd, isTrue);
  });

  test(
    'AiCandidate.fromJson prefers match when both match and estimate exist',
    () {
      final candidate = AiCandidate.fromJson({
        'name': 'nasi putih',
        'portion_g': 150,
        'confidence': 0.9,
        'match': {
          'id': 'food-rice',
          'name': 'Nasi putih',
          'kcal_100g': 130,
          'protein_100g': 2.7,
          'carb_100g': 28.2,
          'fat_100g': 0.3,
          'source': 'tkpi',
        },
        'estimate': {
          'kcal_100g': 999,
          'protein_100g': 1,
          'carb_100g': 1,
          'fat_100g': 1,
        },
      });

      expect(candidate.match, isNotNull);
      expect(candidate.match!.id, 'food-rice');
      expect(candidate.estimate, isNotNull);
      expect(candidate.isMatched, isTrue);
      expect(candidate.isEstimated, isFalse);
      expect(candidate.canAdd, isTrue);
    },
  );
}
