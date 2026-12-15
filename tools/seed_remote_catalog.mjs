// Seeds the Supabase `foods_global` table with the bundled catalog
// (app/assets/catalog/foods_seed.json, TKPI working copy) plus the small
// curated list of common prepared dishes the working copy lacks
// (tools/catalog/curated_prepared.json). The `foods_global_bump_catalog_state`
// trigger bumps catalog_state.version once per upsert statement, so clients
// pull the delta on their next launch without any manual version bump here.
//
// Usage (PowerShell):
//   $env:SUPABASE_SERVICE_ROLE_KEY=(npx.cmd --yes supabase@latest status --output json | ConvertFrom-Json).SERVICE_ROLE_KEY
//   node tools/seed_remote_catalog.mjs
//
// Env: SUPABASE_URL (default http://127.0.0.1:54421), SUPABASE_SERVICE_ROLE_KEY.
// Never hardcode or print the service key.

import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const url = (process.env.SUPABASE_URL ?? 'http://127.0.0.1:54421').replace(/\/$/, '');
const key = process.env.SUPABASE_SERVICE_ROLE_KEY;
if (!key) {
  console.error('SUPABASE_SERVICE_ROLE_KEY is not set. Get it from `npx.cmd --yes supabase@latest status --output json`.');
  process.exit(1);
}

// Same namespace as tools/catalog/generate.mjs so curated IDs never collide with TKPI IDs.
const NAMESPACE = '72fa0cd4-ac5b-4b62-b792-3db5fbb156d1';

function uuidv5(name) {
  const ns = Buffer.from(NAMESPACE.replace(/-/g, ''), 'hex');
  const hash = crypto
    .createHash('sha1')
    .update(Buffer.concat([ns, Buffer.from(name, 'utf8')]))
    .digest();
  const bytes = Buffer.from(hash.subarray(0, 16));
  bytes[6] = (bytes[6] & 0x0f) | 0x50;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  const hex = bytes.toString('hex');
  return `${hex.slice(0, 8)}-${hex.slice(8, 12)}-${hex.slice(12, 16)}-${hex.slice(16, 20)}-${hex.slice(20)}`;
}

const slug = (value) =>
  value
    .toLowerCase()
    .normalize('NFKD')
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-|-$/g, '');

const seed = JSON.parse(
  fs.readFileSync(path.join(root, 'app/assets/catalog/foods_seed.json'), 'utf8'),
);
const curated = JSON.parse(
  fs.readFileSync(path.join(root, 'tools/catalog/curated_prepared.json'), 'utf8'),
);

const rows = [];
const existingNames = new Set();
for (const food of seed.foods) {
  existingNames.add(food.name.toLowerCase());
  rows.push({
    id: food.id,
    name: food.name,
    category: food.category ?? null,
    kcal_100g: food.kcal_100g,
    protein_100g: food.protein_100g,
    carb_100g: food.carb_100g,
    fat_100g: food.fat_100g,
    fiber_100g: food.fiber_100g ?? null,
    servings: food.servings ?? [],
    source: food.source ?? 'tkpi',
    verified: food.verified ?? false,
    image_url: food.image_url ?? null,
  });
}

let added = 0;
let skipped = 0;
for (const food of curated.foods) {
  const normalized = food.name.trim().toLowerCase();
  if (existingNames.has(normalized)) {
    skipped++;
    continue;
  }
  existingNames.add(normalized);
  rows.push({
    id: uuidv5(`kalori:kurasi:${slug(food.name)}`),
    name: food.name,
    category: food.category ?? null,
    kcal_100g: food.kcal_100g,
    protein_100g: food.protein_100g,
    carb_100g: food.carb_100g,
    fat_100g: food.fat_100g,
    fiber_100g: food.fiber_100g ?? null,
    servings: food.servings ?? [],
    source: 'admin',
    verified: false,
    image_url: food.image_url ?? null,
  });
  added++;
}

const authHeaders = { apikey: key, Authorization: `Bearer ${key}` };
const upsertHeaders = {
  ...authHeaders,
  'Content-Type': 'application/json',
  Prefer: 'resolution=merge-duplicates,return=minimal',
};

const batchSize = 200;
let batches = 0;
for (let i = 0; i < rows.length; i += batchSize) {
  const batch = rows.slice(i, i + batchSize);
  const response = await fetch(`${url}/rest/v1/foods_global?on_conflict=id`, {
    method: 'POST',
    headers: upsertHeaders,
    body: JSON.stringify(batch),
  });
  if (!response.ok) {
    console.error(`Upsert failed at row ${i}: HTTP ${response.status}`);
    console.error((await response.text()).slice(0, 300));
    process.exit(1);
  }
  batches++;
  console.log(`upserted ${Math.min(i + batchSize, rows.length)}/${rows.length}`);
}

// The database trigger bumps catalog_state.version once per upsert statement.
// Read it back for the summary; the seed itself never patches catalog_state.
let versionNote = '';
try {
  const stateResponse = await fetch(
    `${url}/rest/v1/catalog_state?id=eq.1&select=version`,
    { headers: authHeaders },
  );
  if (stateResponse.ok) {
    const stateRows = await stateResponse.json();
    const version = stateRows?.[0]?.version;
    if (version !== undefined) {
      versionNote = `, catalog_state.version=${version} (bumped by trigger across ${batches} statement(s))`;
    }
  }
} catch {
  // The summary read is best effort; the seed already succeeded.
}

console.log(
  `done: tkpi=${seed.foods.length}, curated_added=${added}, curated_skipped=${skipped}, total=${rows.length}, target=${url}${versionNote}`,
);
