# Local testing guide

Everything runs on this machine with the local Supabase stack (Docker). No cloud
project or external account is required except internet access + a Gemini API
key for the AI photo feature.

Ports used by this repo's local stack (shifted to avoid clashing with other
local Supabase projects):

| Service | URL |
|---|---|
| Supabase API / Edge Functions | http://127.0.0.1:54421 |
| Postgres | `postgresql://postgres:postgres@127.0.0.1:54422/postgres` |
| Supabase Studio | http://127.0.0.1:54423 |
| Mailpit (local emails) | http://127.0.0.1:54424 |
| Flutter app (local) | http://127.0.0.1:3000 |
| Landing site (Astro dev) | http://127.0.0.1:4321 |

PowerShell notes: use `npm.cmd` / `npx.cmd` (the `.ps1` shims are blocked by the
execution policy). If `flutter` is not on PATH: `$env:Path = 'C:\src\flutter\bin;' + $env:Path`.

## 1. Start Supabase (Docker Desktop must be running)

```powershell
cd C:\explore\calories
npx.cmd --yes supabase@latest start -x storage-api,imgproxy,realtime,logflare,vector,supavisor
```

Check status / keys: `npx.cmd --yes supabase@latest status`.

The app now defaults to Supabase Cloud (`app/lib/core/config/app_config.dart`). To test
against this local stack, run Flutter with the local overrides:

```powershell
cd C:\explore\calories\app
flutter run -d chrome --web-port=3000 `
  --dart-define=SUPABASE_URL=http://127.0.0.1:54421 `
  --dart-define=SUPABASE_PUBLISHABLE_KEY=<local publishable key from supabase status> `
  --dart-define=OAUTH_REDIRECT_URL=http://127.0.0.1:3000/
```

### Seed the server catalog (required for AI photo matching)

The app bundles 1,146 TKPI foods + 22 curated prepared dishes in its local Drift
database, but the `vision-estimate` Edge Function matches AI candidates against
the Supabase `foods_global` table. On a fresh local database that table is empty,
so every candidate comes back as "estimasi AI". Seed it once:

```powershell
cd C:\explore\calories
$env:SUPABASE_SERVICE_ROLE_KEY = (npx.cmd --yes supabase@latest status --output json | ConvertFrom-Json).SERVICE_ROLE_KEY
node tools/seed_remote_catalog.mjs
```

This upserts 1,168 rows (`source` `tkpi`/`admin`); the
`foods_global_bump_catalog_state` trigger bumps `catalog_state.version` on each
write, so clients pull the updated catalog on the next launch/reload. Re-run it
after `supabase db reset` (which wipes the table).
The 22 curated dishes in `tools/catalog/curated_prepared.json` (nasi goreng,
telur mata sapi, kerupuk, bakso, soto ayam, etc.) are internal estimates, not
nutritionist-reviewed.

## 2. Start the Edge Functions (needed for barcode, AI photo, delete account)

```powershell
cd C:\explore\calories
npx.cmd --yes supabase@latest functions serve --env-file supabase/functions/.env
```

Leave this terminal open. `supabase/functions/.env` is gitignored and holds
`GEMINI_API_KEY` + `GEMINI_MODEL=gemini-3.5-flash`. Barcode uses Open Food Facts
(internet); AI photo calls Gemini (internet + key).

## 3. Run the app

Option A — quick development with hot reload (no COOP/COEP; Drift falls back to
IndexedDB, still persistent):

```powershell
cd C:\explore\calories\app
flutter run -d chrome --web-port=3000
```

Option B — production-like build with COOP/COEP/OPFS (closer to Cloudflare):

```powershell
cd C:\explore\calories\app
flutter build web --release --no-wasm-dry-run
cd C:\explore\calories
node tools/serve_web.mjs 3000
```

Open http://127.0.0.1:3000.

## 4. Create a test account

Local email confirmation is disabled, so any address works (e.g.
`tes1@example.com`, password at least 6 characters). Use the **Daftar** tab on
the login page; you go straight into onboarding. Emails (if any) land in
Mailpit at http://127.0.0.1:54424. Inspect data in Studio at
http://127.0.0.1:54423.

## 5. What to try

- Onboarding 6 steps -> dashboard (hero remaining kcal, gauge, macro tiles).
- `+` / search: search "nasi", pick a food, choose portion (gram/centong/porsi), save.
- Custom food, favorite star, edit/delete an entry (tap an entry).
- Riwayat (7/30 days), Berat (log weight), Akun (export JSON/CSV, legal pages).
- Barcode: `/catat/scan` -> manual code `5449000000996` (Coca-Cola) or any OFF product.
  Camera scanning needs a real device/permission (localhost is a secure context in Chrome).
- Foto AI: `/catat/foto` -> pick any food photo -> candidates -> adjust portion -> add.
  Free quota: 5 photos/day (server-enforced in `usage_daily`).
- Offline: DevTools -> Network -> Offline, add an entry, go online -> pending badge and sync.
- Delete account: Akun -> Hapus akun -> type `HAPUS` (cascades in local DB).
- Landing: `cd landing; $env:PUBLIC_APP_URL='http://127.0.0.1:3000'; npm.cmd run dev` -> http://127.0.0.1:4321.

The bundled catalog (`app/assets/catalog/foods_seed.json`, 1,146 foods) is
imported into the local Drift database on first login. No remote catalog seed
is needed.

## 6. Reset / stop

- Reset Supabase data (users, entries, quota; re-applies migrations):
  `npx.cmd --yes supabase@latest db reset`
- Reset the browser's local app data: DevTools -> Application -> Storage ->
  Clear site data (or use an incognito window). That clears Drift (OPFS/IndexedDB)
  and the saved auth session.
- Stop everything: Ctrl+C the Flutter/functions/preview terminals, then
  `npx.cmd --yes supabase@latest stop` (stops only this project's containers).

## 7. Run tests

```powershell
cd C:\explore\calories\app
flutter analyze
flutter test --timeout 120s
flutter build web --release --no-wasm-dry-run

cd C:\explore\calories\landing
npm.cmd run build

npx.cmd --yes deno@2.1.4 test --allow-net=127.0.0.1 supabase/functions/_shared/
```

Integration tests against local Supabase are opt-in:

```powershell
$env:SYNC_LOCAL_TEST='1'; flutter test test/sync/sync_supabase_integration_test.dart
$env:CATALOG_LOCAL_TEST='1'; $env:SUPABASE_SERVICE_KEY=(npx.cmd --yes supabase@latest status --output json | ConvertFrom-Json).SERVICE_ROLE_KEY; flutter test test/sync/catalog_supabase_integration_test.dart
```

Both create `*-test-*` users; clean them up with
`docker exec supabase_db_calories psql -U postgres -d postgres -c "delete from auth.users where email like '%test-%';"`.
