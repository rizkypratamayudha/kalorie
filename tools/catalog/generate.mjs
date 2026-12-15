#!/usr/bin/env node
// Generates app/assets/catalog/foods_seed.json from the bundled TKPI working
// copy (tools/catalog/data/tkpi_clean.csv) and the curated household-serving
// overrides (tools/catalog/urt_overrides.json).
//
// Usage (Node.js >= 18, no npm dependencies):
//   node tools/catalog/generate.mjs           # write the seed JSON
//   node tools/catalog/generate.mjs --check   # verify the committed seed is current
//
// The output is byte-for-byte deterministic: same inputs -> same file, same
// sha256. See tools/catalog/README.md for provenance, the ID scheme and the
// column mapping.

import { createHash } from 'node:crypto';
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, relative, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = resolve(HERE, '..', '..');
const CSV_PATH = resolve(HERE, 'data', 'tkpi_clean.csv');
const OVERRIDES_PATH = resolve(HERE, 'urt_overrides.json');
const OUTPUT_PATH = resolve(REPO_ROOT, 'app', 'assets', 'catalog', 'foods_seed.json');

/** Schema version of the generated asset. Bump when the seed content changes. */
export const SEED_VERSION = 1;

/** Value stored in `source` of the generated asset (not a DB enum). */
export const SEED_SOURCE = 'tkpi-working-copy';

/**
 * Fixed UUIDv5 namespace for TKPI catalog row IDs.
 *
 * Row id = UUIDv5(TKPI_NAMESPACE, `kalori:tkpi:<normalized name>`), lowercase.
 * `normalized name` is the `food_name_normalized` column of tkpi_clean.csv
 * (trimmed, single spaces, lowercase). Remote catalog seeding can reuse this
 * scheme verbatim to produce the same ID for the same food.
 */
export const TKPI_NAMESPACE = '72fa0cd4-ac5b-4b62-b792-3db5fbb156d1';
export const ID_KEY_PREFIX = 'kalori:tkpi:';

/**
 * Source CSV columns (per 100 g) -> seed JSON fields.
 * Inspected on the 2026-12-15 snapshot of tkpi_clean.csv (41 columns).
 */
const COLUMNS = {
  sourceId: 'food_id',
  name: 'food_name_original',
  normalizedName: 'food_name_normalized',
  category: 'category_original',
  kcal: 'energy_kcal',
  protein: 'protein_g',
  fat: 'fat_g',
  carb: 'carbohydrate_g',
  fiber: 'fiber_g',
  unitBasis: 'unit_basis',
  cleanedAt: 'cleaned_at',
};

const REQUIRED_COLUMNS = Object.values(COLUMNS);

/** Minimal RFC 4180 CSV parser (quoted fields, "" escapes, CRLF/LF, BOM). */
export function parseCsv(text) {
  let input = text;
  if (input.charCodeAt(0) === 0xfeff) input = input.slice(1);

  const rows = [];
  let row = [];
  let field = '';
  let inQuotes = false;
  let fieldStarted = false;

  for (let i = 0; i < input.length; i++) {
    const ch = input[i];
    if (inQuotes) {
      if (ch === '"') {
        if (input[i + 1] === '"') {
          field += '"';
          i++;
        } else {
          inQuotes = false;
        }
      } else {
        field += ch;
      }
      continue;
    }
    if (ch === '"') {
      if (fieldStarted) {
        throw new Error(`Unexpected quote inside an unquoted field at offset ${i}`);
      }
      inQuotes = true;
      fieldStarted = true;
    } else if (ch === ',') {
      row.push(field);
      field = '';
      fieldStarted = false;
    } else if (ch === '\n' || ch === '\r') {
      if (ch === '\r' && input[i + 1] === '\n') i++;
      row.push(field);
      rows.push(row);
      row = [];
      field = '';
      fieldStarted = false;
    } else {
      field += ch;
      fieldStarted = true;
    }
  }
  if (inQuotes) throw new Error('Unterminated quoted field at end of CSV');
  if (fieldStarted || field !== '' || row.length > 0) {
    row.push(field);
    rows.push(row);
  }
  // Drop a trailing blank line, if any.
  return rows.filter((r) => !(r.length === 1 && r[0] === ''));
}

function collapseSpaces(value) {
  return value.replace(/\s+/g, ' ').trim();
}

/** Lowercase, trimmed, single-spaced key used for IDs and override lookups. */
export function normalizeKey(value) {
  return collapseSpaces(value).toLowerCase();
}

/** RFC 4122 UUIDv5 (SHA-1, name-based) with lowercase hex output. */
export function uuidV5(namespaceUuid, name) {
  const ns = Buffer.from(namespaceUuid.replace(/-/g, ''), 'hex');
  if (ns.length !== 16) throw new Error(`Invalid UUID namespace: ${namespaceUuid}`);
  const hash = createHash('sha1')
    .update(ns)
    .update(Buffer.from(name, 'utf8'))
    .digest();
  const bytes = Buffer.from(hash.subarray(0, 16));
  bytes[6] = (bytes[6] & 0x0f) | 0x50; // version 5
  bytes[8] = (bytes[8] & 0x3f) | 0x80; // RFC 4122 variant
  const hex = bytes.toString('hex');
  return `${hex.slice(0, 8)}-${hex.slice(8, 12)}-${hex.slice(12, 16)}-${hex.slice(16, 20)}-${hex.slice(20)}`;
}

export function tkpiId(normalizedName) {
  return uuidV5(TKPI_NAMESPACE, `${ID_KEY_PREFIX}${normalizedName}`);
}

const UUID_V5_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-5[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/;
const DECIMAL_RE = /^\d+(?:\.\d+)?$/;

/**
 * Parses a non-negative decimal written with a dot. `empty` decides what an
 * empty cell means: 'null' -> null, 'zero' -> 0 with a warning, 'error' -> fail.
 */
function parseDecimal(raw, { field, errors, warnings, empty, id }) {
  const text = (raw ?? '').trim();
  if (text === '') {
    if (empty === 'null') return null;
    if (empty === 'zero') {
      warnings.push(`${id}: ${field} is empty in the source CSV; stored as 0`);
      return 0;
    }
    errors.push(`${field} is required but empty`);
    return null;
  }
  if (!DECIMAL_RE.test(text)) {
    errors.push(`${field} is not a non-negative dot-decimal number: ${JSON.stringify(raw)}`);
    return null;
  }
  const value = Number(text);
  if (!Number.isFinite(value) || value < 0) {
    errors.push(`${field} is not a finite non-negative number: ${JSON.stringify(raw)}`);
    return null;
  }
  // Strip floating point noise; the source has at most 1 decimal today.
  return Math.round(value * 10000) / 10000;
}

function validateServings(raw, key, errors) {
  const out = [];
  if (!Array.isArray(raw)) {
    errors.push(`overrides[${JSON.stringify(key)}]: must be an array of {label, grams}`);
    return out;
  }
  for (const [index, item] of raw.entries()) {
    const where = `overrides[${JSON.stringify(key)}][${index}]`;
    if (item === null || typeof item !== 'object' || Array.isArray(item)) {
      errors.push(`${where}: must be an object with label and grams`);
      continue;
    }
    const label = typeof item.label === 'string' ? collapseSpaces(item.label) : '';
    const grams = item.grams;
    let ok = true;
    if (!label) {
      errors.push(`${where}: label must be a non-empty string`);
      ok = false;
    }
    if (typeof grams !== 'number' || !Number.isFinite(grams) || grams <= 0) {
      errors.push(`${where}: grams must be a positive number`);
      ok = false;
    }
    if (ok) out.push({ label, grams: Math.round(grams * 100) / 100 });
  }
  return out;
}

/**
 * Builds the seed document. Throws an Error listing every validation problem
 * when the inputs are invalid.
 */
export function buildSeed({ csvText, overridesDoc }) {
  const errors = [];
  const warnings = [];

  const rows = parseCsv(csvText);
  if (rows.length === 0) throw new Error('CSV is empty');
  const header = rows[0].map((h) => h.trim());
  const missingColumns = REQUIRED_COLUMNS.filter((c) => !header.includes(c));
  if (missingColumns.length > 0) {
    throw new Error(`CSV is missing required columns: ${missingColumns.join(', ')}`);
  }
  const idx = Object.fromEntries(header.map((name, i) => [name, i]));

  // --- Overrides -----------------------------------------------------------
  if (overridesDoc === null || typeof overridesDoc !== 'object' || Array.isArray(overridesDoc)) {
    throw new Error('urt_overrides.json must be a JSON object');
  }
  const rawOverrides = overridesDoc.overrides;
  if (rawOverrides === null || typeof rawOverrides !== 'object' || Array.isArray(rawOverrides)) {
    throw new Error('urt_overrides.json must contain an "overrides" object');
  }
  const overrideServings = new Map();
  for (const [key, value] of Object.entries(rawOverrides)) {
    const normalized = normalizeKey(key);
    if (normalized !== key) {
      errors.push(
        `urt_overrides.json key ${JSON.stringify(key)} must be normalized (lowercase, single spaces)`,
      );
    }
    if (overrideServings.has(normalized)) {
      errors.push(`urt_overrides.json key ${JSON.stringify(key)} is duplicated after normalization`);
      continue;
    }
    const servings = validateServings(value, key, errors);
    overrideServings.set(normalized, servings);
  }

  // --- Rows ----------------------------------------------------------------
  const foods = [];
  const seenIds = new Set();
  const seenKeys = new Set();
  const seenNames = new Set();
  const seenSourceIds = new Set();
  const seenCategories = new Set();
  let missingFiber = 0;
  let cleanedAtMax = null;

  for (let r = 1; r < rows.length; r++) {
    const cells = rows[r];
    const sourceRowNumber = r + 2; // 1-based file line, counting the header
    if (cells.length !== header.length) {
      errors.push(
        `CSV row ${sourceRowNumber}: expected ${header.length} columns, got ${cells.length}`,
      );
      continue;
    }
    const get = (col) => cells[idx[col]];
    const sourceId = collapseSpaces(get(COLUMNS.sourceId));
    const label = sourceId || `CSV row ${sourceRowNumber}`;
    const rowErrors = [];
    const rowWarnings = [];

    if (!sourceId) rowErrors.push('food_id is empty');
    else if (seenSourceIds.has(sourceId)) rowErrors.push(`duplicate food_id ${sourceId}`);
    seenSourceIds.add(sourceId);

    const name = collapseSpaces(get(COLUMNS.name));
    const normalizedName = collapseSpaces(get(COLUMNS.normalizedName)).toLowerCase();
    if (!name) rowErrors.push('food_name_original is empty');
    if (!normalizedName) rowErrors.push('food_name_normalized is empty');

    const category = collapseSpaces(get(COLUMNS.category));
    if (!category) rowErrors.push('category_original is empty');

    const unitBasis = collapseSpaces(get(COLUMNS.unitBasis));
    if (unitBasis !== 'per 100g') {
      rowErrors.push(`unit_basis must be "per 100g", got ${JSON.stringify(get(COLUMNS.unitBasis))}`);
    }

    const parseOpts = { errors: rowErrors, warnings: rowWarnings, id: label };
    const kcal = parseDecimal(get(COLUMNS.kcal), { ...parseOpts, field: 'energy_kcal', empty: 'error' });
    const protein = parseDecimal(get(COLUMNS.protein), { ...parseOpts, field: 'protein_g', empty: 'zero' });
    const carb = parseDecimal(get(COLUMNS.carb), { ...parseOpts, field: 'carbohydrate_g', empty: 'error' });
    const fat = parseDecimal(get(COLUMNS.fat), { ...parseOpts, field: 'fat_g', empty: 'zero' });
    const fiber = parseDecimal(get(COLUMNS.fiber), { ...parseOpts, field: 'fiber_g', empty: 'null' });

    const id = tkpiId(normalizedName);
    if (normalizedName) {
      if (seenKeys.has(normalizedName)) {
        rowErrors.push(`duplicate normalized name ${JSON.stringify(normalizedName)}`);
      }
      seenKeys.add(normalizedName);
      if (!UUID_V5_RE.test(id)) rowErrors.push(`generated id is not a lowercase UUIDv5: ${id}`);
      if (seenIds.has(id)) rowErrors.push(`duplicate generated id ${id}`);
      seenIds.add(id);
    }
    if (name) {
      const displayKey = normalizeKey(name);
      if (seenNames.has(displayKey)) rowErrors.push(`duplicate name ${JSON.stringify(name)}`);
      seenNames.add(displayKey);
    }

    let servings = [];
    if (normalizedName && overrideServings.has(normalizedName)) {
      for (const serving of overrideServings.get(normalizedName)) {
        servings.push({ label: serving.label, grams: serving.grams });
      }
    }

    const cleanedAt = collapseSpaces(get(COLUMNS.cleanedAt));
    if (Number.isNaN(Date.parse(cleanedAt))) {
      rowErrors.push(`cleaned_at is not a timestamp: ${JSON.stringify(get(COLUMNS.cleanedAt))}`);
    } else if (cleanedAtMax === null || Date.parse(cleanedAt) > Date.parse(cleanedAtMax)) {
      cleanedAtMax = cleanedAt;
    }

    if (rowErrors.length > 0) {
      for (const message of rowErrors) errors.push(`${label}: ${message}`);
      continue;
    }
    for (const message of rowWarnings) warnings.push(message);
    seenCategories.add(category);
    if (fiber === null) missingFiber++;

    foods.push({
      id,
      name,
      category,
      kcal_100g: kcal,
      protein_100g: protein,
      carb_100g: carb,
      fat_100g: fat,
      fiber_100g: fiber,
      servings,
      source: 'tkpi',
      verified: false,
    });
  }

  // Every override must point at a food that exists in the CSV.
  for (const key of overrideServings.keys()) {
    if (!seenKeys.has(key)) {
      errors.push(
        `urt_overrides.json key ${JSON.stringify(key)} does not match any food_name_normalized in the CSV`,
      );
    }
  }

  if (foods.length === 0) errors.push('No valid foods were produced');
  if (cleanedAtMax === null) errors.push('Could not derive generated_at from cleaned_at');

  if (errors.length > 0) {
    const shown = errors.slice(0, 50).map((e) => `  - ${e}`).join('\n');
    const more = errors.length > 50 ? `\n  ... and ${errors.length - 50} more` : '';
    throw new Error(
      `Catalog seed validation failed (${errors.length} problem(s)):\n${shown}${more}`,
    );
  }

  const seed = {
    version: SEED_VERSION,
    source: SEED_SOURCE,
    generated_at: cleanedAtMax,
    foods,
  };

  return {
    seed,
    stats: {
      total: foods.length,
      categories: seenCategories.size,
      missingFiber,
      overrides: overrideServings.size,
      foodsWithServings: foods.filter((f) => f.servings.length > 0).length,
      warnings,
    },
  };
}

function main() {
  const check = process.argv.includes('--check');
  const unknownArgs = process.argv.slice(2).filter((a) => a !== '--check');
  if (unknownArgs.length > 0) {
    console.error(`Unknown argument(s): ${unknownArgs.join(' ')}`);
    process.exit(2);
  }

  let result;
  try {
    const csvText = readFileSync(CSV_PATH, 'utf8');
    const overridesDoc = JSON.parse(readFileSync(OVERRIDES_PATH, 'utf8'));
    result = buildSeed({ csvText, overridesDoc });
  } catch (error) {
    console.error(error instanceof Error ? error.message : String(error));
    process.exit(1);
  }

  const { seed, stats } = result;
  const text = `${JSON.stringify(seed, null, 2)}\n`;
  const sha256 = createHash('sha256').update(text, 'utf8').digest('hex');
  const shownOutput = relative(REPO_ROOT, OUTPUT_PATH).replace(/\\/g, '/');

  for (const warning of stats.warnings) console.warn(`warning: ${warning}`);
  console.log(`foods: ${stats.total}`);
  console.log(`categories: ${stats.categories}`);
  console.log(`missing fiber: ${stats.missingFiber}`);
  console.log(`serving overrides: ${stats.overrides} keys, ${stats.foodsWithServings} foods with servings`);
  console.log(`version: ${seed.version} | source: ${seed.source} | generated_at: ${seed.generated_at}`);
  console.log(`bytes: ${Buffer.byteLength(text, 'utf8')}`);
  console.log(`sha256: ${sha256}`);

  if (check) {
    if (!existsSync(OUTPUT_PATH)) {
      console.error(`FAIL: ${shownOutput} does not exist; run node tools/catalog/generate.mjs`);
      process.exit(1);
    }
    const current = readFileSync(OUTPUT_PATH, 'utf8');
    if (current !== text) {
      console.error(`FAIL: ${shownOutput} is out of date; run node tools/catalog/generate.mjs`);
      process.exit(1);
    }
    console.log(`OK: ${shownOutput} matches the generator output`);
    return;
  }

  mkdirSync(dirname(OUTPUT_PATH), { recursive: true });
  writeFileSync(OUTPUT_PATH, text, 'utf8');
  console.log(`wrote ${shownOutput}`);
}

const invokedDirectly = process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url);
if (invokedDirectly) {
  main();
}
