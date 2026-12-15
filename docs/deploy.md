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
   npx.cmd --yes supabase@latest db push          # applies all migrations (schema, image_url, catalog trigger, table grants, activities)
   ```

2. Deploy the Edge Functions and set the Gemini secret:

   ```powershell
   npx.cmd --yes supabase@latest functions deploy barcode-lookup
   npx.cmd --yes supabase@latest functions deploy vision-estimate
   npx.cmd --yes supabase@latest functions deploy delete-account
   npx.cmd --yes supabase@latest secrets set GEMINI_API_KEY=<new-rotated-key> GEMINI_MODEL=gemini-2.5-flash
   ```

   Optional kill switch: `AI_PHOTO_ENABLED=false`.

3. Seed the shared catalog (1,146 TKPI + 22 curated dishes) into the cloud `foods_global`. The
   `foods_global_bump_catalog_state` trigger bumps `catalog_state.version` automatically on every
   write, so clients pull the updated catalog:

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

`AppConfig` defaults to the production Supabase Cloud project
(`https://xdzfklzcfqfclbhovmne.supabase.co`) and the live `/app/` auth redirect. Build the
app served under `/app/` on the same domain as the landing page, with Google OAuth enabled:

```powershell
cd C:\explore\calories\app
flutter build web --release --no-wasm-dry-run --base-href /app/ `
  --dart-define=GOOGLE_OAUTH_ENABLED=true `
  -o C:\explore\calories\app\build\web-app
```

`SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`, and `OAUTH_REDIRECT_URL` dart-defines can still
override the defaults for staging or local development.

Output: `app/build/web-app` (includes `sqlite3.wasm`, `drift_worker.js`, `manifest.json`,
icons, and `vercel.json`).

> Rebuild whenever the Supabase URL/key, app code, web assets, or base path change. The
> current production build uses project `xdzfklzcfqfclbhovmne` and `--base-href /app/`.

---

## 3. Deploy app + landing together (current production setup)

The live site is a single Vercel static project (`kalori-landing`) serving:

- **Landing** at <https://kaloriku.my.id> (root)
- **Flutter PWA** at <https://kaloriku.my.id/app/> (static files copied to `landing/dist/app`)
- `www.kaloriku.my.id` → 308 redirect to `https://kaloriku.my.id`

`landing/vercel.json` holds the unified headers: landing CSP/Permissions-Policy (root only) and
COOP/COEP/CORP + wasm content-type + no-cache for `/app/*`.

```powershell
cd C:\explore\calories
cd landing; npm.cmd run build; cd ..
Remove-Item landing\dist\app -Recurse -Force -ErrorAction SilentlyContinue
Copy-Item app\build\web-app landing\dist\app -Recurse
Remove-Item landing\dist\app\vercel.json -Force -ErrorAction SilentlyContinue
npx.cmd vercel deploy landing\dist --project kalori-landing --prod --yes
```

Build-time public variables for the landing:

- `PUBLIC_SITE_URL=https://kaloriku.my.id`
- `PUBLIC_APP_URL=https://kaloriku.my.id/app`
- `PUBLIC_CONTACT_EMAIL=masrizki87@gmail.com`

DNS at the registrar (DomaiNesia): apex `A` records `216.198.79.1` and `64.29.17.1`, `www`
`CNAME` to the Vercel target shown for the project. Add custom domains `kaloriku.my.id` and
`www.kaloriku.my.id` (redirect to apex) to the Vercel project. Vercel **Hobby is non-commercial**;
a paid product needs Pro, or move static hosting to Cloudflare Pages (keep the `/app` header
rules in mind).

---

## 4. Supabase Auth URLs and email

In Supabase Dashboard → Authentication → URL Configuration:

- **Site URL:** `https://kaloriku.my.id/app/`
- **Redirect URLs:** `https://kaloriku.my.id/app/**`, `https://kaloriku.my.id/**`

Email confirmation is currently disabled (`mailer_autoconfirm = true`) so users can sign up
immediately while no SMTP provider is configured. Re-enable it once custom SMTP is set up
(Resend/Brevo/etc.) and keep the Site URL pointing at `/app/`.

### Google OAuth

The app already ships the "Lanjut dengan Google" button and the
`signInWithOAuth(OAuthProvider.google, redirectTo: https://kaloriku.my.id/app/)` flow. It stays
hidden until built with `--dart-define=GOOGLE_OAUTH_ENABLED=true` (after the provider is enabled).

1. Google Cloud Console → APIs & Services → Credentials → OAuth client ID (Web application):
   - Authorized redirect URI: `https://xdzfklzcfqfclbhovmne.supabase.co/auth/v1/callback`
   - Authorized JavaScript origin (optional): `https://kaloriku.my.id`
2. Supabase Dashboard → Authentication → Providers → Google: enable and paste Client ID + Secret
   (or set `external_google_enabled` / `external_google_client_id` / `external_google_secret` via
   the Management API).
3. Rebuild and deploy the app with `--dart-define=GOOGLE_OAUTH_ENABLED=true`. Returning users land
   on `https://kaloriku.my.id/app/`; new Google users go through onboarding automatically.

### Password reset

The login screen has "Lupa password?" (sends `resetPasswordForEmail` with redirect
`https://kaloriku.my.id/app/`). Opening the recovery link lands on the app's
`/reset-password` route, where the user sets a new password (`updateUser`). This flow was verified
end-to-end on the live domain; actual email delivery requires custom SMTP (otherwise the built-in
mailer is heavily rate-limited).

---

## 5. Post-deploy verification

1. **Headers** (app at `/app/`):

   ```powershell
   curl.exe -sI https://kaloriku.my.id/app/ | Select-String "cross-origin|x-content|referrer|content-security"
   curl.exe -sI https://kaloriku.my.id/app/sqlite3.wasm | Select-String "content-type|cross-origin"
   curl.exe -sI https://kaloriku.my.id/ | Select-String "content-security|permissions-policy"
   ```

   Expect `Cross-Origin-Opener-Policy: same-origin`, `Cross-Origin-Embedder-Policy: require-corp`,
   `Content-Type: application/wasm` on `/app/sqlite3.wasm`; landing CSP on `/` and none on `/app/`.

2. **Auth**: with `mailer_autoconfirm` currently on, sign up on `https://kaloriku.my.id/app/` and
   check you get a session immediately; complete onboarding, add an entry, reload → session and
   data persist. Once SMTP is configured and confirmations re-enabled, verify the email link.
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

- [ ] Rotate the Gemini API key again (the latest key was also shared in chat); update Supabase secret and local `.env`.
- [ ] Tighten Edge Function CORS to the app origin(s); redeploy.
- [ ] TKPI data: obtain written permission from Kemenkes **or** replace the dataset
      (`THIRD_PARTY_NOTICES.md`); do not publish commercially with the working copy until resolved.
- [ ] Nutritionist review of the 37 household-serving estimates and the 22 curated dishes.
- [ ] Legal review of the four legal documents; contact email is currently `masrizki87@gmail.com`.
- [ ] Add Open Food Facts photo attribution (CC-BY-SA) in the UI/legal page.
- [ ] Confirm `PRD` claims ("gratis untuk fitur inti", "tanpa iklan", quota) still match the product.
- [ ] Configure SMTP and re-enable email confirmation (currently `mailer_autoconfirm = true`).
- [ ] Delete the cloud test account `tes.cloud@example.com` before public launch.
- [ ] Commit and push repository changes.
- [ ] Optional: analytics/crash reporting (PostHog/Sentry) — not wired yet.
- [ ] Optional: custom service worker if full offline app-shell caching is needed (Flutter 3.50's
      generated `flutter_service_worker.js` unregisters itself).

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
