// Edge Function: barcode-lookup
//
// POST { "barcode": "5449000000996" }
//   -> cache hit in foods_global  => 200 { found: true, source: "cache", food }
//   -> Open Food Facts hit        => insert cache row, 200 { found: true, source: "off", food }
//   -> product not found / no kcal or name => 404 { found: false }
//   -> OFF down/timeout           => 502 { error: "off_unavailable" }
//
// See tech-stack.md §9 and implementation-plan.md T3.1.

import { corsPreflightResponse } from '../_shared/cors.ts';
import { errorResponse, jsonResponse, methodNotAllowed } from '../_shared/http.ts';
import { authenticate } from '../_shared/supabase.ts';
import { consumeQuota, quotaExhausted } from '../_shared/quota.ts';
import { FOOD_COLUMNS, toFoodRow } from '../_shared/foods.ts';

const BARCODE_PATTERN = /^[0-9]{8,14}$/;
const QUOTA_FEATURE = 'barcode';
const QUOTA_LIMIT = 60;
const OFF_TIMEOUT_MS = 8000;
const OFF_USER_AGENT = 'Kaloriku/1.0 (+https://kaloriku.my.id)';
const OFF_PRODUCT_URL = 'https://world.openfoodfacts.org/api/v2/product';

interface OffProduct {
  name: string;
  brand: string | null;
  kcal: number;
  protein: number;
  carb: number;
  fat: number;
  fiber: number | null;
  imageUrl: string | null;
}

/** Returns a trimmed https URL or null. Rejects http/data/relative values. */
function httpsUrl(value: unknown): string | null {
  if (typeof value !== 'string') return null;
  const trimmed = value.trim();
  if (!trimmed.startsWith('https://') || trimmed.length <= 'https://'.length) {
    return null;
  }
  try {
    const parsed = new URL(trimmed);
    return parsed.protocol === 'https:' ? trimmed : null;
  } catch {
    return null;
  }
}

type OffOutcome =
  | { kind: 'found'; product: OffProduct }
  | { kind: 'not_found' }
  | { kind: 'unavailable' };

/** Returns a finite, non-negative number or null. Rejects booleans/empty strings. */
function nonNegativeNumber(value: unknown): number | null {
  let n: number;
  if (typeof value === 'number') {
    n = value;
  } else if (typeof value === 'string' && value.trim().length > 0) {
    n = Number(value);
  } else {
    return null;
  }
  if (!Number.isFinite(n) || n < 0) return null;
  return n;
}

async function fetchOpenFoodFacts(barcode: string): Promise<OffOutcome> {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), OFF_TIMEOUT_MS);
  let status: number;
  let rawBody: string;
  try {
    const response = await fetch(`${OFF_PRODUCT_URL}/${barcode}.json`, {
      method: 'GET',
      headers: {
        'User-Agent': OFF_USER_AGENT,
        Accept: 'application/json',
      },
      signal: controller.signal,
    });
    status = response.status;
    rawBody = await response.text();
  } catch {
    // Network error, DNS failure or timeout: never leak details to the client.
    console.warn('barcode-lookup: Open Food Facts request failed');
    return { kind: 'unavailable' };
  } finally {
    clearTimeout(timer);
  }

  if (status === 404) return { kind: 'not_found' };
  if (status < 200 || status >= 300) {
    console.warn('barcode-lookup: Open Food Facts returned non-2xx status', { status });
    return { kind: 'unavailable' };
  }

  let payload: unknown;
  try {
    payload = JSON.parse(rawBody);
  } catch {
    console.warn('barcode-lookup: Open Food Facts returned invalid JSON');
    return { kind: 'unavailable' };
  }
  if (!payload || typeof payload !== 'object') return { kind: 'not_found' };

  const record = payload as Record<string, unknown>;
  if (record.status === 0) return { kind: 'not_found' };

  const product = record.product;
  if (!product || typeof product !== 'object') return { kind: 'not_found' };
  const fields = product as Record<string, unknown>;

  const name = typeof fields.product_name === 'string' ? fields.product_name.trim() : '';
  if (name.length === 0) return { kind: 'not_found' };

  const nutriments =
    fields.nutriments && typeof fields.nutriments === 'object'
      ? (fields.nutriments as Record<string, unknown>)
      : {};

  // kcal from energy-kcal_100g; fall back to energy_100g (kJ) / 4.184.
  let kcal = nonNegativeNumber(nutriments['energy-kcal_100g']);
  if (kcal === null) {
    const energyKj = nonNegativeNumber(nutriments['energy_100g']);
    if (energyKj !== null) kcal = energyKj / 4.184;
  }
  if (kcal === null) return { kind: 'not_found' };

  const protein = nonNegativeNumber(nutriments['proteins_100g']) ?? 0;
  const carb = nonNegativeNumber(nutriments['carbohydrates_100g']) ?? 0;
  const fat = nonNegativeNumber(nutriments['fat_100g']) ?? 0;
  const fiber = nonNegativeNumber(nutriments['fiber_100g']);

  const brandRaw = typeof fields.brands === 'string' ? fields.brands.trim() : '';
  const brand = brandRaw.length > 0 ? brandRaw : null;

  // Prefer the small front photo; fall back to the larger image_url. Store
  // https URLs only so the client never loads mixed content.
  const imageUrl =
    httpsUrl(fields.image_front_small_url) ?? httpsUrl(fields.image_url);

  return {
    kind: 'found',
    product: { name, brand, kcal, protein, carb, fat, fiber, imageUrl },
  };
}

async function handle(req: Request): Promise<Response> {
  if (req.method === 'OPTIONS') return corsPreflightResponse();
  if (req.method !== 'POST') return methodNotAllowed();

  // 1. Verify the caller's JWT.
  let auth;
  try {
    auth = await authenticate(req);
  } catch {
    console.error('barcode-lookup: failed to initialise Supabase clients');
    return errorResponse(500, 'internal_error');
  }
  if (!auth) return errorResponse(401, 'unauthorized');

  // 2. Validate the barcode.
  let body: unknown;
  try {
    body = await req.json();
  } catch {
    return errorResponse(400, 'invalid_barcode');
  }
  const barcode =
    body && typeof body === 'object' && !Array.isArray(body)
      ? (body as Record<string, unknown>).barcode
      : undefined;
  if (typeof barcode !== 'string' || !BARCODE_PATTERN.test(barcode)) {
    return errorResponse(400, 'invalid_barcode');
  }

  // 3. Consume daily quota (user-scoped client so auth.uid() resolves).
  let quota;
  try {
    quota = await consumeQuota(auth.userClient, QUOTA_FEATURE, QUOTA_LIMIT);
  } catch {
    console.error('barcode-lookup: consume_quota failed');
    return errorResponse(500, 'internal_error');
  }
  if (!quota.allowed) {
    return errorResponse(429, 'quota_exhausted', { quota: quotaExhausted(quota) });
  }

  // 4. Cache lookup (service role).
  const { data: cached, error: cacheError } = await auth.serviceClient
    .from('foods_global')
    .select(FOOD_COLUMNS)
    .eq('barcode', barcode)
    .is('deleted_at', null)
    .maybeSingle();
  if (cacheError) {
    console.error('barcode-lookup: foods_global cache lookup failed');
    return errorResponse(500, 'internal_error');
  }
  if (cached) {
    return jsonResponse({
      found: true,
      source: 'cache',
      food: toFoodRow(cached as Record<string, unknown>),
    });
  }

  // 5. Fetch from Open Food Facts.
  const outcome = await fetchOpenFoodFacts(barcode);
  if (outcome.kind === 'not_found') {
    return jsonResponse({ found: false }, 404);
  }
  if (outcome.kind === 'unavailable') {
    return errorResponse(502, 'off_unavailable');
  }

  // 6. Cache the new row in foods_global (service role; DB generates the id).
  const product = outcome.product;
  const insertPayload = {
    name: product.name,
    brand: product.brand,
    barcode,
    kcal_100g: product.kcal,
    protein_100g: product.protein,
    carb_100g: product.carb,
    fat_100g: product.fat,
    fiber_100g: product.fiber,
    servings: [],
    category: null,
    source: 'off',
    verified: false,
    image_url: product.imageUrl,
  };

  const { data: inserted, error: insertError } = await auth.serviceClient
    .from('foods_global')
    .insert(insertPayload)
    .select(FOOD_COLUMNS)
    .single();
  if (!insertError && inserted) {
    return jsonResponse({
      found: true,
      source: 'off',
      food: toFoodRow(inserted as Record<string, unknown>),
    });
  }

  // Insert raced with another request (unique live barcode index): select again.
  console.warn('barcode-lookup: insert did not return a row, reselecting', {
    code: insertError?.code ?? null,
  });
  const { data: existing, error: reselectError } = await auth.serviceClient
    .from('foods_global')
    .select(FOOD_COLUMNS)
    .eq('barcode', barcode)
    .is('deleted_at', null)
    .maybeSingle();
  if (!reselectError && existing) {
    return jsonResponse({
      found: true,
      source: 'off',
      food: toFoodRow(existing as Record<string, unknown>),
    });
  }
  console.error('barcode-lookup: cache insert and reselect failed');
  return errorResponse(500, 'internal_error');
}

Deno.serve(async (req) => {
  try {
    return await handle(req);
  } catch {
    console.error('barcode-lookup: unhandled error');
    return errorResponse(500, 'internal_error');
  }
});
