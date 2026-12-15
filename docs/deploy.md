# Deployment guide (Cloudflare Pages and Vercel)

This project has three deployable pieces:

| Piece | What it is | Where it runs |
|---|---|---|
| **App** | Flutter web PWA (`app/build/web`, static) | Cloudflare Pages **or** Vercel |
| **Landing** | Astro static site (`landing/dist`) | Cloudflare Pages **or** Vercel |
| **Backend** | Supabase Postgres + Auth + 3 Edge Functions | Supabase Cloud only (not Vercel/Cloudflare Functions) |

Headers differ per host:

- Cloudflare Pages reads `app/web/_headers` and `landing/public/_headers` (copied into the build output).
- Vercel ignores `_headers`; use `app/web/vercel.json` (copied into `app/build/web`) and `landing/vercel.json`.

Both hosts are static hosting only. **Neither build image ships the Flutter SDK**, so build the
app locally or in CI and upload the static output (prebuilt). The Astro landing can be built by
either host directly.

---

## 0. Prerequisites

- Cloud accounts: Supabase (project in **Singapore**), a host (Cloudflare and/or Vercel), a domain.
- CLIs: Flutter 3.50.x (`C:\src\flutter\bin`), Node 22, Supabase CLI (`npx.cmd --yes supabase@latest`),
  Wrangler (`npx.cmd wrangler`) or Vercel CLI (`npx.cmd vercel`).
- PowerShell note: use `npm.cmd` / `npx.cmd` (the `.ps1` shims are blocked on this machine).
- Never commit secrets. `supabase/functions/.env`, `.env*` are gitignored.

---

## 1. Supabase Cloud (backend)

1. Create the project (region Singapore) and note the **Project URL**, **publishable key**
   (`sb_publishable_...`) and **service_role key** (server only).

   ```powershell
   cd C:\explore\calories
   npx.cmd --yes supabase@latest login
   npx.cmd --yes supabase@latest link --project-ref <project-ref>
   npx.cmd --yes supabase@latest db push          # applies both migrations
   ```

2. Deploy the Edge Functions and set the Gemini secret:

   ```powershell
   npx.cmd --yes supabase@latest functions deploy barcode-lookup
   npx.cmd --yes supabase@latest functions deploy vision-estimate
   npx.cmd --yes supabase@latest functions deploy delete-account
   npx.cmd --yes supabase@latest secrets set GEMINI_API_KEY=<new-rotated-key> GEMINI_MODEL=gemini-2.5-flash
   ```

   Optional kill switch: `AI_PHOTO_ENABLED=false`.

3. Seed the shared catalog (1,146 TKPI + 22 curated dishes) into the cloud `foods_global`, then
   check it bumped `catalog_state.version`:

   ```powershell
   $env:SUPABASE_URL = 'https://<project-ref>.supabase.co'
   $env:SUPABASE_SERVICE_ROLE_KEY = '<service_role key>'
   node tools\seed_remote_catalog.mjs
   ```

   Without this step the AI photo flow still works but every candidate is labelled "estimasi AI"
   (no database match).

4. Auth settings (Supabase dashboard → Authentication → URL Configuration):
   - **Site URL**: `https://app.<your-domain>` (or the Vercel/Pages URL).
   - **Redirect URLs**: add `https://app.<your-domain>/**` and the preview URLs you use.
   - Cloud email confirmation is **on** by default: new users see "Akun dibuat. Cek email..." and
     must confirm before signing in. Configure custom SMTP for production (the built-in mailer is
     rate-limited); or disable confirmation only for a private staging project.
   - Google Sign-In is not wired in the app yet (the button is hidden); skip until needed.

5. CORS: the Edge Functions answer `Access-Control-Allow-Origin: *` for now. Before public launch,
   change `supabase/functions/_shared/cors.ts` to allow only the app origin(s), redeploy the functions.

---

## 2. Build the app for the cloud

`AppConfig` defaults to the local stack. Point it at the cloud at build time:

```powershell
cd C:\explore\calories\app
flutter build web --release --no-wasm-dry-run `
  --dart-define=SUPABASE_URL=https://<project-ref>.supabase.co `
  --dart-define=SUPABASE_PUBLISHABLE_KEY=<publishable-key>
```

Output: `app/build/web` (includes `_headers`, `vercel.json`, `sqlite3.wasm`, `drift_worker.js`,
`manifest.json`, icons).

> Rebuild whenever the Supabase URL/key, app code, or web assets change.

---

## 3. Deploy the app

### Option A — Cloudflare Pages (recommended for the app)

`_headers` works natively and the free plan allows commercial use.

```powershell
cd C:\explore\calories
npx.cmd wrangler pages project create kalori-app --production-branch main
npx.cmd wrangler pages deploy app\build\web --project-name kalori-app --branch main
```

Then add the custom domain (`app.<your-domain>`) in Pages → Custom domains. Cloudflare serves
`_headers` automatically: COOP/COEP/CORP, no-cache for `index.html` / `flutter_bootstrap.js` /
`flutter_service_worker.js`, `application/wasm` for `sqlite3.wasm`.

### Option B — Vercel

`app/web/vercel.json` (copied into `app/build/web`) carries the same headers for Vercel.

```powershell
cd C:\explore\calories
npx.cmd vercel login
npx.cmd vercel deploy app\build\web --prod
```

- Deploy the **prebuilt folder** (`app/build/web`); do not ask Vercel to build Flutter (its image
  has no Flutter SDK; installing it per build is slow and fragile).
- Add the custom domain in the Vercel project settings.
- Vercel **Hobby is non-commercial**; a paid product needs a Pro plan. Cloudflare Pages avoids
  this restriction.

### CI alternative (GitHub Actions)

Build Flutter in Actions, then either:
- `npx wrangler pages deploy app/build/web --project-name kalori-app` with `CLOUDFLARE_API_TOKEN`, or
- `npx vercel deploy app/build/web --prod --token $VERCEL_TOKEN`.

Keep the Supabase publishable key (public by design) in build args; never expose the service_role
key to the frontend.

---

## 4. Deploy the landing site

Set the three public variables first (`PUBLIC_APP_URL` = deployed app URL,
`PUBLIC_SITE_URL` = landing domain, `PUBLIC_CONTACT_EMAIL` = monitored mailbox). They are inlined
at build time, so changing one requires a rebuild/redeploy.

### Cloudflare Pages

- Root directory: `landing`
- Build command: `npm run build`
- Output directory: `dist`
- Environment variables: `PUBLIC_APP_URL`, `PUBLIC_SITE_URL`, `PUBLIC_CONTACT_EMAIL`,
  `NODE_VERSION=22` (needs Node ≥ 22.23.4).
- Or upload the local build: `cd landing; npm.cmd run build; cd ..; npx.cmd wrangler pages deploy landing\dist --project-name kalori-landing`.
- `landing/public/_headers` is copied into `dist/_headers` and applied by Cloudflare.

### Vercel

- Import the repo, **Root Directory** `landing`, Framework Preset **Astro**; build `npm run build`,
  output `dist`.
- Add the same three `PUBLIC_*` environment variables for Production (and Preview if wanted).
- `landing/vercel.json` mirrors the security/CSP and cache headers from `_headers`.

---

## 5. Post-deploy verification

1. **Headers** (app):

   ```powershell
   curl.exe -sI https://app.<your-domain>/ | Select-String "cross-origin|x-content|referrer"
   curl.exe -sI https://app.<your-domain>/sqlite3.wasm | Select-String "content-type|content-length"
   ```

   Expect `Cross-Origin-Opener-Policy: same-origin`, `Cross-Origin-Embedder-Policy: require-corp`,
   `Content-Type: application/wasm`, and `Cache-Control: no-cache` on `index.html`.

2. **Auth**: sign up on the deployed domain (cloud confirmation email arrives; confirm, then sign
   in), complete onboarding, add an entry, reload → session and data persist.
3. **Sync**: second browser/device with the same account → data converges.
4. **Edge Functions**: barcode `5449000000996` returns the product (and its OFF photo under COEP —
   if the image is blocked by `require-corp`, see Troubleshooting); photo AI returns candidates.
5. **PWA**: install prompt / iOS "Add to Home Screen" instructions, standalone launch, offline
   reload works from the service worker cache.
6. **Legal & account**: `/privasi`, `/ketentuan`, `/disclaimer`, `/lisensi` (app and landing);
   delete-account flow on a throwaway account.
7. **Landing**: `/`, legal pages, 404, OG image, all "Buka aplikasi" buttons point to the app URL.
8. Run **Lighthouse** (mobile) on the app and landing; record scores.

---

## 6. Security, legal and data checklist (must be done before public launch)

- [ ] Rotate the Gemini API key that was shared in chat; update Supabase secret and local `.env`.
- [ ] Tighten Edge Function CORS to the app origin(s); redeploy.
- [ ] TKPI data: obtain written permission from Kemenkes **or** replace the dataset
      (`THIRD_PARTY_NOTICES.md`); do not publish commercially with the working copy until resolved.
- [ ] Nutritionist review of the 37 household-serving estimates and the 22 curated dishes.
- [ ] Legal review of the four legal documents; replace `privasi@kalori.app` with a monitored email.
- [ ] Add Open Food Facts photo attribution (CC-BY-SA) in the UI/legal page.
- [ ] Confirm `PRD` claims ("gratis untuk fitur inti", "tanpa iklan", quota) still match the product.
- [ ] Commit and push the repository (there are still no commits on `main`).
- [ ] Optional: analytics/crash reporting (PostHog/Sentry) — not wired yet.

---

## 7. Rollback and troubleshooting

| Symptom | Likely cause / fix |
|---|---|
| App loads but login says connection failed | Wrong `SUPABASE_URL` / publishable key baked at build; rebuild with the cloud values |
| Sign-up succeeds but login fails | Cloud email confirmation is on; confirm the email first or configure SMTP/disable |
| AI photo always "estimasi AI" | Cloud `foods_global` not seeded → run `tools/seed_remote_catalog.mjs` against cloud |
| Barcode / AI returns 401 | Missing or expired user session; sign in again. Functions also verify JWT themselves |
| `SharedArrayBuffer`/OPFS warnings, slower Drift | COOP/COEP headers missing — check `_headers` (Cloudflare) or `vercel.json` (Vercel) |
| OFF product photos missing in the app | Cross-origin image blocked by COEP `require-corp`; verify OFF sends CORS headers, or relax to `credentialless`, or proxy images |
| 404 on `/privasi` in landing after deploy | Host must serve `.html` clean URLs (Cloudflare Pages does; on Vercel set `cleanUrls: true` if needed) |
| Rollback | Cloudflare Pages → Deployments → Rollback; Vercel → Deployments → Promote previous. Supabase: dashboard backups / PITR |

Local rollback of data in development: `npx.cmd --yes supabase@latest db reset` (wipes local data).
