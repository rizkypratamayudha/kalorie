// Shape and normalization helpers for `foods_global` rows returned to clients.
//
// The wire contract is the snake_case row limited to the columns the client
// needs (no timestamps / deleted_at). Numeric columns are coerced to JSON
// numbers so clients never see PostgREST numeric strings.

export const FOOD_COLUMNS =
  'id,name,brand,barcode,kcal_100g,protein_100g,carb_100g,fat_100g,fiber_100g,servings,category,source,verified,image_url';

export interface FoodRow {
  id: string;
  name: string;
  brand: string | null;
  barcode: string | null;
  kcal_100g: number;
  protein_100g: number;
  carb_100g: number;
  fat_100g: number;
  fiber_100g: number | null;
  servings: unknown[];
  category: string | null;
  source: string;
  verified: boolean;
  image_url: string | null;
}

function toNumber(value: unknown): number {
  const n = typeof value === 'number' ? value : Number(value);
  return Number.isFinite(n) ? n : 0;
}

export function toFoodRow(row: Record<string, unknown>): FoodRow {
  return {
    id: String(row.id),
    name: String(row.name),
    brand: row.brand === null || row.brand === undefined ? null : String(row.brand),
    barcode: row.barcode === null || row.barcode === undefined ? null : String(row.barcode),
    kcal_100g: toNumber(row.kcal_100g),
    protein_100g: toNumber(row.protein_100g),
    carb_100g: toNumber(row.carb_100g),
    fat_100g: toNumber(row.fat_100g),
    fiber_100g:
      row.fiber_100g === null || row.fiber_100g === undefined
        ? null
        : toNumber(row.fiber_100g),
    servings: Array.isArray(row.servings) ? row.servings : [],
    category: row.category === null || row.category === undefined ? null : String(row.category),
    source: String(row.source),
    verified: row.verified === true,
    image_url:
      typeof row.image_url === 'string' && row.image_url.trim().length > 0
        ? row.image_url.trim()
        : null,
  };
}
