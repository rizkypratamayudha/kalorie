import { assertEquals } from 'jsr:@std/assert@1';
import { toFoodRow } from './foods.ts';

Deno.test('toFoodRow normalizes numeric columns and preserves contract shape', () => {
  const row = toFoodRow({
    id: 'abc',
    name: 'Nasi putih',
    brand: null,
    barcode: '12345678',
    kcal_100g: '130',
    protein_100g: 2.7,
    carb_100g: '28.2',
    fat_100g: 0.3,
    fiber_100g: null,
    servings: [{ label: 'centong', grams: 100 }],
    category: null,
    source: 'off',
    verified: false,
    image_url: 'https://upload.wikimedia.org/example.jpg',
  });
  assertEquals(row, {
    id: 'abc',
    name: 'Nasi putih',
    brand: null,
    barcode: '12345678',
    kcal_100g: 130,
    protein_100g: 2.7,
    carb_100g: 28.2,
    fat_100g: 0.3,
    fiber_100g: null,
    servings: [{ label: 'centong', grams: 100 }],
    category: null,
    source: 'off',
    verified: false,
    image_url: 'https://upload.wikimedia.org/example.jpg',
  });
});

Deno.test('toFoodRow defaults missing servings and keeps numeric fiber', () => {
  const row = toFoodRow({
    id: 'id2',
    name: 'Apel',
    brand: 'X',
    barcode: null,
    kcal_100g: 52,
    protein_100g: 0.3,
    carb_100g: 14,
    fat_100g: 0.2,
    fiber_100g: '2.4',
    servings: null,
    category: 'buah',
    source: 'tkpi',
    verified: true,
  });
  assertEquals(row.servings, []);
  assertEquals(row.fiber_100g, 2.4);
  assertEquals(row.brand, 'X');
  assertEquals(row.category, 'buah');
  assertEquals(row.verified, true);
  assertEquals(row.image_url, null);
});

Deno.test('toFoodRow trims image_url and treats blank values as null', () => {
  const withUrl = toFoodRow({
    id: 'id3',
    name: 'Produk',
    kcal_100g: 10,
    source: 'off',
    image_url: '  https://images.openfoodfacts.org/a.jpg  ',
  });
  assertEquals(withUrl.image_url, 'https://images.openfoodfacts.org/a.jpg');

  const blank = toFoodRow({
    id: 'id4',
    name: 'Produk',
    kcal_100g: 10,
    source: 'off',
    image_url: '   ',
  });
  assertEquals(blank.image_url, null);
});
