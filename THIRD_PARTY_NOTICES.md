# Third-party notices

Kaloriku bundles or depends on the following third-party data and components.
This file records provenance and license status; it is not legal advice.

## TKPI food catalog working copy (bundled seed)

> **Development working copy — do not publicly distribute until written
> permission from Kemenkes is obtained or the dataset is replaced.**

The bundled food catalog (`app/assets/catalog/foods_seed.json`) is generated
from `tools/catalog/data/tkpi_clean.csv`, a working copy of the Indonesian
TKPI (Tabel Komposisi Pangan Indonesia) food composition table.

| | |
|---|---|
| Upstream repository | <https://github.com/intanypurbasari/food-nutrition> |
| Raw file used | <https://raw.githubusercontent.com/intanypurbasari/food-nutrition/main/data_clean/tkpi_clean.csv> |
| Upstream path | `data_clean/tkpi_clean.csv` |
| Upstream commit | `af16f6086762b5a2bb93f82ec98516ce782a80fe` (2026-10-18T09:26:38Z) |
| Retrieved | 2026-12-15 |
| File sha256 | `d6488fc99d6693d6c37003d7214dfe3ec71a31b4756a5583aee81fcd870c90b6` |
| Rows | 1,146 foods, 13 categories |
| Derived data | Each CSV row records `source = TKPI` and `source_url = https://www.panganku.org/id-ID/view`. |

### License status

- The upstream GitHub repository is published under the **MIT License**, but
  that license covers the repository's **code**, not the underlying food
  composition data.
- The data is derived from **Kemenkes RI (TKPI) / panganku.org**. No explicit
  license permitting redistribution — in particular commercial redistribution
  — is included with the working copy.
- **Status: unclear / not cleared for commercial redistribution.**
- The seed therefore exists only as an **internal development working copy**
  bundled into local development builds. **Do not publish or publicly
  distribute the app with this data until written permission from Kemenkes is
  obtained or the dataset is replaced** with a properly licensed source.
- Before release, either obtain written permission, replace the dataset, or
  strip the TKPI-derived seed (keeping custom foods and other licensed
  sources). Follow-up is tracked for the release/legal phase (T4.4).
- The remote Supabase `foods_global` table is seeded with this data for
  development/testing only (local stack and cloud project); keep the public
  distribution caveat above until the license is resolved.

### Household serving overrides

`tools/catalog/urt_overrides.json` adds household serving units (e.g. one
`centong` of rice = 100 g) to 37 foods. These values are **original internal
estimates curated for Kaloriku**, not from Kemenkes, and are **not
nutritionist-reviewed**. They require nutritionist review before launch.

See `tools/catalog/README.md` for the generator, ID scheme, column mapping
and validation summary.

## Other third-party components

| Component | Use | License / status |
|---|---|---|
| Plus Jakarta Sans | App font (`app/assets/fonts/`) | SIL Open Font License 1.1 - include the OFL text and attribution on the license/attribution page (T4.4). |
| Space Grotesk | Display font for the isolated "Fuel" design lab prototype only (`app/lib/features/dev/design_lab/`, `app/assets/fonts/SpaceGrotesk-*.ttf`) | SIL Open Font License 1.1 - Copyright 2020 The Space Grotesk Project Authors (<https://github.com/floriankarsten/space-grotesk>). Include the OFL text and attribution on the license/attribution page before any production use; remove the font files if the design direction is not adopted. |
| Flutter / Dart | App framework | BSD-style licenses; Flutter bundles attribution in the generated `LICENSES` registry. |
| Open Food Facts | Planned barcode lookup (not bundled in this task) | ODbL — attribution and possible share-alike obligations on cached `foods_global` rows; evaluate before shipping barcode data. |
