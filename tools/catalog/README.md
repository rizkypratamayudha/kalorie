# Catalog seed tooling (`tools/catalog/`)

Generates `app/assets/catalog/foods_seed.json`, the food catalog bundled into
the Kaloriku app and imported into local Drift on first launch (T1.5).

> **License caveat — read before distributing.** The seed is built from a
> **development working copy** of the Indonesian TKPI table taken from
> [`intanypurbasari/food-nutrition`](https://github.com/intanypurbasari/food-nutrition).
> The upstream repository's **code** is MIT-licensed, but the data is derived
> from Kemenkes TKPI / panganku.org and has **no clear license for commercial
> redistribution**. The bundled seed is for internal development only:
> **do not publicly distribute until written permission from Kemenkes is
> obtained or the dataset is replaced.** See `THIRD_PARTY_NOTICES.md` at the
> repo root.

## Files

| Path | Purpose |
|---|---|
| `data/tkpi_clean.csv` | Upstream working copy, kept untouched (1,146 data rows, 41 columns, 364,571 bytes). |
| `data/SOURCE.json` | Machine-readable provenance: URLs, retrieval date, upstream commit, sha256, license status. |
| `urt_overrides.json` | Curated household serving units (URT), keyed by normalized TKPI food name. **Internal estimates**, not from Kemenkes. |
| `generate.mjs` | Dependency-free Node.js (≥ 18) generator + validator. |
| `../../app/assets/catalog/foods_seed.json` | Generated asset (bundled via `app/pubspec.yaml`). |

The loader (`app/lib/core/db/catalog_seeder.dart`) only knows the JSON schema
below and never reads the CSV or this folder. Replacing the dataset is a
generator + data change, not an app-code change.

## Source & provenance

| | |
|---|---|
| Source repository | <https://github.com/intanypurbasari/food-nutrition> |
| Raw URL | <https://raw.githubusercontent.com/intanypurbasari/food-nutrition/main/data_clean/tkpi_clean.csv> |
| Upstream path | `data_clean/tkpi_clean.csv` |
| Upstream commit for this file | `af16f6086762b5a2bb93f82ec98516ce782a80fe` (2026-10-18T09:26:38Z) |
| Retrieved | 2026-12-15 |
| CSV sha256 | `d6488fc99d6693d6c37003d7214dfe3ec71a31b4756a5583aee81fcd870c90b6` |
| CSV size / rows / columns | 364,571 bytes / 1,146 data rows / 41 columns |
| Upstream snapshot time | `cleaned_at = 2026-10-18T08:34:45.007301Z` (all rows) |
| Upstream `source` / `source_url` columns | `TKPI` / `https://www.panganku.org/id-ID/view` |
| License | **Unclear for data reuse.** Repo code: MIT. Data: derived from Kemenkes TKPI / panganku.org — internal development use only. |

## Regenerating the seed

Requires Node.js 18+ (developed with Node 22). No npm packages are needed.

```powershell
node tools/catalog/generate.mjs           # validate + write app/assets/catalog/foods_seed.json
node tools/catalog/generate.mjs --check   # CI mode: fail if the committed asset is stale
```

`--check` is a pure verification: it rebuilds the output in memory and compares
it byte-for-byte with `app/assets/catalog/foods_seed.json`.

### Determinism

Running the generator twice produces byte-identical output:

- foods stay in CSV order (`food_id` ascending);
- no wall-clock time is embedded — `generated_at` is the upstream snapshot
  timestamp `max(cleaned_at)` from the CSV;
- JSON is `JSON.stringify(seed, null, 2)` with a trailing `\n` (UTF-8, LF);
- numbers are normalized to at most 4 decimals and `servings[].grams` keeps
  whole grams as integers.

Current output: **387,719 bytes**,
sha256 `28999760e5c61f15bb345aa02298c27c9984be8e8d98ff247fc4815f39a3a423`.

## Column mapping (`tkpi_clean.csv` → `foods_seed.json`)

All nutrients in the CSV are already per 100 g (`unit_basis = per 100g` on all
1,146 rows; the generator rejects any other value).

| Seed field | CSV column | Notes |
|---|---|---|
| `id` | derived from `food_name_normalized` | UUIDv5, see [ID scheme](#id-scheme). |
| `name` | `food_name_original` | Whitespace collapsed and trimmed; keeps the TKPI display casing and the English name in parentheses. |
| `category` | `category_original` | 13 categories, e.g. `Serealia`, `Ikan/Kerang/Udang dll`. |
| `kcal_100g` | `energy_kcal` | Already kcal (not kJ). Required, ≥ 0. |
| `protein_100g` | `protein_g` | ≥ 0; blank → `0` with a warning. |
| `carb_100g` | `carbohydrate_g` | ≥ 0. |
| `fat_100g` | `fat_g` | ≥ 0; blank → `0` with a warning. |
| `fiber_100g` | `fiber_g` | `null` when the cell is empty (221 rows). |
| `servings` | `urt_overrides.json` | `[]` unless an override key matches `food_name_normalized`. |
| `source` | constant `"tkpi"` | Matches the `foods_global.source` enum. |
| `verified` | constant `false` | No row is nutritionist-verified yet. |

Other CSV columns (`food_id`, `water_g`, minerals, vitamins, `notes`,
`completeness_score`, …) are validated where listed below but not emitted.
`food_id` is only used to detect duplicate source rows; it is not part of the
stable ID.

### Data normalization rules

- Dot decimals only; non-negative, finite, rounded to ≤ 4 decimals. Commas or
  other formats fail the build.
- `fiber_g` blank → `null`. `protein_g` / `fat_g` blank → `0` plus a build
  warning (two rows in this snapshot: `tkpi_1103` Melase has no protein,
  `tkpi_0710` Salak has no fat).
- `food_name_normalized` is trimmed, collapsed to single spaces and
  lowercased; it is the stable key for IDs and overrides. It differs from a
  naive lowercase of `food_name_original` in 7 rows (apostrophes and `+`
  stripped upstream), so the CSV column is authoritative.

### Build fails when…

- a required CSV column is missing, or a row has the wrong column count;
- a `food_id`, display name (case-insensitive, collapsed) or normalized name
  is duplicated — duplicate names are detected both on the raw key and on the
  normalized key and on the generated ID;
- `energy_kcal` / `carbohydrate_g` is missing, non-numeric, negative or not a
  dot decimal; `unit_basis` is not `per 100g`; `cleaned_at` is not a timestamp;
- an override key is not already normalized, is duplicated, has non-positive
  or non-numeric `grams`, or does not match any `food_name_normalized` row.

## ID scheme

```
id = UUIDv5( namespace = 72fa0cd4-ac5b-4b62-b792-3db5fbb156d1,
             name      = "kalori:tkpi:" + food_name_normalized )
```

- Output is lowercase RFC 4122 UUIDv5 (SHA-1, version nibble `5`, variant
  `8/9/a/b`).
- The namespace is a fixed UUID dedicated to Kalori TKPI catalog rows, pinned
  in `generate.mjs` (`TKPI_NAMESPACE`). The key prefix is `kalori:tkpi:`.
- IDs depend only on the normalized name, so re-running the generator, or
  re-running it on a newer TKPI snapshot with renumbered `food_id`s, yields the
  same ID for the same food. Renamed foods get new IDs.
- All 1,146 generated IDs are unique (checked by the generator and by
  `app/test/catalog/foods_seed_asset_test.dart`).
- **Remote seeding can reuse this scheme verbatim**: hash the same
  `kalori:tkpi:<normalized name>` key with the same namespace to link a
  `foods_global` cloud row to its bundled seed row. No other file currently
  computes these IDs.

## Seed JSON schema (`app/assets/catalog/foods_seed.json`)

```json
{
  "version": 1,
  "source": "tkpi-working-copy",
  "generated_at": "2026-10-18T08:34:45.007301Z",
  "foods": [
    {
      "id": "0f0c2d1e-...-5...",
      "name": "Nasi",
      "category": "Serealia",
      "kcal_100g": 180,
      "protein_100g": 3,
      "carb_100g": 39.8,
      "fat_100g": 0.3,
      "fiber_100g": 0.2,
      "servings": [
        { "label": "centong", "grams": 100 },
        { "label": "porsi", "grams": 150 }
      ],
      "source": "tkpi",
      "verified": false
    }
  ]
}
```

- `version` is the seed schema/content version. The loader compares it with
  the local `meta['catalog_seed_version']`; bump `SEED_VERSION` in
  `generate.mjs` whenever the bundled content changes so existing installs
  re-import it.
- `generated_at` is the upstream CSV snapshot timestamp (not build time).
- `servings` is an ordered array of `{ "label": string, "grams": number > 0 }`.

## Household serving overrides (`urt_overrides.json`)

> **Internal estimates — not from Kemenkes and not nutritionist-reviewed.**
> Values are conservative household-portion estimates curated for Kaloriku
> app. Review and sign-off by a nutritionist is required before launch.

- Keys are the exact `food_name_normalized` of a row in `tkpi_clean.csv`.
  The generator fails if a key matches no row, so the file cannot drift from
  the dataset silently.
- `grams` is the approximate edible weight of one household unit. Labels use
  full Indonesian words (`sendok makan`, `sendok teh`, `centong`, `porsi`,
  `mangkuk`, `butir`, `potong`, `lembar`, `buah`, `gelas`, `siung`).
- Current snapshot: **37 overrides**, each on one food (37 foods with at least
  one serving; 1,109 foods keep `servings: []`). Examples: `nasi` → centong
  100 g, porsi 150 g; `telur ayam ras` → butir 55 g; `tempe kedelai murni,
  mentah` → potong 85 g; `roti putih` → lembar 30 g; `susu sapi, segar` →
  gelas 200 g.
- Foods named in the task brief that are **not** in this TKPI snapshot were
  skipped: there is no `bakso`, `mi instan`, or `nasi putih` row. `nasi` is
  the plain cooked-rice entry; `mi kering` / `mi basah` are the generic noodle
  rows, and prepared dishes such as `mie ayam`, `mie bakso`, `gado-gado` and
  `soto …` exist as their own entries.

## Validation summary (snapshot 2026-12-15)

| Check | Result |
|---|---|
| Valid CSV rows → foods | 1,146 (100%) |
| Columns / row-shape mismatches | 0 |
| Duplicate `food_id` / display names / normalized names | 0 / 0 / 0 |
| Unique UUIDv5 IDs | 1,146 / 1,146 |
| Categories | 13 |
| Missing fiber (`null`) | 221 |
| Blank protein normalized to 0 (warning) | 1 (`tkpi_1103` Melase) |
| Blank fat normalized to 0 (warning) | 1 (`tkpi_0710` Salak) |
| Foods with serving overrides | 37 (37 override keys) |
| Output size | 387,719 bytes |
| Output sha256 | `28999760e5c61f15bb345aa02298c27c9984be8e8d98ff247fc4815f39a3a423` |

### Spot check — 20 items against the source CSV

Values are per 100 g as emitted in the seed; each row was compared with the
corresponding `tkpi_clean.csv` columns (`energy_kcal`, `protein_g`, `fat_g`,
`carbohydrate_g`, `fiber_g`).

| Food | kcal | Protein | Fat | Carb | Fiber |
|---|---:|---:|---:|---:|---:|
| Nasi | 180 | 3 | 0.3 | 39.8 | 0.2 |
| Nasi beras merah | 149 | 2.8 | 0.4 | 32.5 | 0.3 |
| Bihun goreng instan | 381 | 6.1 | 3.9 | 80.3 | null |
| Tempe kedelai murni, mentah | 201 | 20.8 | 8.8 | 13.5 | 1.4 |
| Tempe kedelai murni, goreng | 350 | 24.5 | 26.6 | 10.4 | 4.2 |
| Tahu, mentah | 80 | 10.9 | 4.7 | 0.8 | 0.1 |
| Tahu goreng | 115 | 9.7 | 8.5 | 2.5 | 0.1 |
| Telur ayam ras, segar (Domestic chicken, egg, fresh) | 154 | 12.4 | 10.8 | 0.7 | 0 |
| Telur ayam kampung, segar (Feral chicken, egg, fresh) | 174 | 10.8 | 14 | 1.2 | 0 |
| Minyak kelapa sawit (Palm oil) | 884 | 0 | 100 | 0 | 0 |
| Gula putih (Sugar cane) | 394 | 0 | 0 | 94 | 0 |
| Susu sapi, segar | 61 | 3.2 | 3.5 | 4.3 | 0 |
| Apel, segar | 58 | 0.3 | 0.4 | 14.9 | 2.6 |
| Pisang ambon, segar (Banana, fresh) | 108 | 1 | 0.8 | 24.3 | 1.9 |
| Jeruk manis, segar (orange, fresh) | 45 | 0.9 | 0.2 | 11.2 | 1.4 |
| Mangga, segar (Mango, fresh) | 52 | 0.7 | 0 | 12.3 | 1.6 |
| Salak, segar (snake fruit, fresh) | 77 | 0.4 | 0 | 20.9 | null |
| Gado-gado | 137 | 6.1 | 3.2 | 21 | 1.1 |
| Mie bakso | 114 | 5.3 | 3 | 16.4 | 0.1 |
| Ayam, daging, segar (Chicken, meat, fresh) | 298 | 18.2 | 25 | 0 | 0 |

## Replacing the dataset

1. Replace `data/tkpi_clean.csv` (and update `data/SOURCE.json`).
2. Update the column mapping in `generate.mjs` only if the header changed.
3. Re-check keys in `urt_overrides.json` against the new `food_name_normalized`
   values; the generator lists every key that no longer matches.
4. Bump `SEED_VERSION` in `generate.mjs` so existing installs re-import.
5. Run `node tools/catalog/generate.mjs`, then `flutter test` in `app/`
   (the asset test checks schema, uniqueness, values and serving count).
6. Update the license/provenance sections here and in `THIRD_PARTY_NOTICES.md`.

## Cloud database

The remote Supabase `foods_global` table is **not** seeded by this task (cloud
deployment is deferred). Only the bundled asset + local Drift import exist
today. If cloud seeding is added later, reuse the ID scheme above so remote and
bundled rows share IDs.
