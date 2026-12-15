import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/features/foods/food_groups.dart';

void main() {
  FoodGroup group(String name, [String? category]) =>
      foodGroupFor(name: name, category: category);

  test('exposes the eight Fuel filter chips in display order', () {
    expect(FoodGroup.values.map((g) => g.label).toList(), [
      'Semua',
      'Makanan pokok',
      'Lauk & protein',
      'Sayur',
      'Buah',
      'Camilan',
      'Minuman',
      'Bumbu',
    ]);
    expect(FoodGroup.values.map((g) => g.key).toList(), [
      'all',
      'staple',
      'protein',
      'vegetable',
      'fruit',
      'snack',
      'drink',
      'seasoning',
    ]);
  });

  test('maps all 13 TKPI categories', () {
    const cases = <String, FoodGroup>{
      'Serealia': FoodGroup.staple,
      'Umbi Berpati': FoodGroup.staple,
      'Daging': FoodGroup.protein,
      'Ikan/Kerang/Udang dll': FoodGroup.protein,
      'Kacang-Kacangan': FoodGroup.protein,
      'Telur': FoodGroup.protein,
      'Susu': FoodGroup.protein,
      'Sayuran': FoodGroup.vegetable,
      'Buah': FoodGroup.fruit,
      'Konfeksioneri': FoodGroup.snack,
      'Minyak/Lemak': FoodGroup.seasoning,
      'Bumbu': FoodGroup.seasoning,
      'Minuman Non Alkohol': FoodGroup.drink,
    };
    for (final entry in cases.entries) {
      expect(group('Makanan uji', entry.key), entry.value, reason: entry.key);
    }
  });

  test('maps staple foods by name and category', () {
    for (final name in [
      'Nasi putih',
      'Beras giling, mentah',
      'Mie goreng',
      'Roti putih',
      'Bubur ayam',
      'Lontong',
      'Ketupat',
    ]) {
      expect(group(name), FoodGroup.staple, reason: name);
    }
    expect(group('Nasi uduk rumahan'), FoodGroup.staple);
    expect(group('Nasi', 'Serealia'), FoodGroup.staple);
  });

  test('maps protein foods including plain dairy', () {
    for (final name in [
      'Ayam goreng',
      'Daging sapi',
      'Ikan goreng',
      'Telur dadar',
      'Tahu isi',
      'Tempe goreng',
      'Kacang tanah',
      'Susu sapi, segar',
      'Keju',
    ]) {
      expect(group(name), FoodGroup.protein, reason: name);
    }
    expect(group('Susu sapi, segar', 'Susu'), FoodGroup.protein);
    expect(group('Ikan teri nasi', 'Ikan/Kerang/Udang dll'), FoodGroup.protein);
  });

  test('maps vegetables and keeps meat soto/sop as protein', () {
    expect(group('Bayam, segar', 'Sayuran'), FoodGroup.vegetable);
    expect(group('Kangkung'), FoodGroup.vegetable);
    expect(group('Sayur sop'), FoodGroup.vegetable);
    expect(group('Sop'), FoodGroup.vegetable);
    expect(group('Soto'), FoodGroup.vegetable);
    expect(group('Soto ayam', 'Daging'), FoodGroup.protein);
    expect(group('Soto ayam'), FoodGroup.protein);
    expect(group('Sop ayam'), FoodGroup.protein);
    expect(group('Pecel', 'Sayuran'), FoodGroup.vegetable);
  });

  test('maps fruit, with fried banana treated as a snack', () {
    expect(group('Pisang, segar', 'Buah'), FoodGroup.fruit);
    expect(group('Apel malang, segar'), FoodGroup.fruit);
    expect(group('Pisang goreng', 'Buah'), FoodGroup.snack);
    expect(group('Pisang goreng'), FoodGroup.snack);
  });

  test('maps snacks by name even when filed under another category', () {
    expect(group('Kerupuk', 'Konfeksioneri'), FoodGroup.snack);
    expect(group('Keripik tempe', 'Kacang-Kacangan'), FoodGroup.snack);
    expect(group('Kue lapis', 'Serealia'), FoodGroup.snack);
    expect(group('Biskuit'), FoodGroup.snack);
    expect(group('Coklat susu, batang', 'Konfeksioneri'), FoodGroup.snack);
    expect(group('Es krim', 'Susu'), FoodGroup.snack);
    expect(group('Gorengan'), FoodGroup.snack);
  });

  test('drinks win over dairy and snack categories for beverage names', () {
    expect(group('Kopi susu', 'Susu'), FoodGroup.drink);
    expect(group('Teh tarik'), FoodGroup.drink);
    expect(group('Jus jeruk'), FoodGroup.drink);
    expect(group('Susu UHT', 'Susu'), FoodGroup.drink);
    expect(group('Susu UHT'), FoodGroup.drink);
    expect(group('Kopi bubuk instant', 'Konfeksioneri'), FoodGroup.drink);
    expect(group('Teh hijau daun kering', 'Konfeksioneri'), FoodGroup.drink);
    expect(
      group('Kelapa muda, air, segar', 'Minuman Non Alkohol'),
      FoodGroup.drink,
    );
    // English "tea" only matches as a word, not inside "steak".
    expect(group('Steak sapi'), FoodGroup.protein);
  });

  test('maps seasonings and oils to Bumbu', () {
    expect(group('Sambal tempe'), FoodGroup.seasoning);
    expect(group('Garam'), FoodGroup.seasoning);
    expect(group('Kecap manis'), FoodGroup.seasoning);
    expect(group('Minyak kelapa', 'Minyak/Lemak'), FoodGroup.seasoning);
    expect(group('Bumbu rendang', 'Bumbu'), FoodGroup.seasoning);
    expect(group('Minyak zaitun'), FoodGroup.seasoning);
  });

  test('foods without category or keywords default to Lauk & protein', () {
    expect(group('Pizza'), FoodGroup.protein);
    expect(group('Mystery food'), FoodGroup.protein);
  });
}
