# Kaloriku landing site

Public marketing site and legal pages for Kaloriku, built with [Astro](https://astro.build) as a
fully static site. It is deployed at <https://kaloriku.my.id>. In production the Flutter PWA is
served from the same origin under `/app/` (<https://kaloriku.my.id/app/>), so the first visit to
the root domain always lands on this marketing page. The site source lives in `landing/`; the
Flutter app is in `app/` and the Supabase backend in `supabase/`.

- Four legal documents + homepage + 404, all in Indonesian.
- "Fuel" visual language: bone background, warm surface, near-black ink, lime accent, Space
  Grotesk display + Plus Jakarta Sans body (bundled via `@fontsource-variable`, no Google Fonts
  CDN at runtime).
- Zero client-side JavaScript, no analytics scripts. Fonts, CSS and real app screenshots are the
  only assets.
- The landing site is **not** the installable PWA. Every "Buka aplikasi" CTA points to the app
  URL (`PUBLIC_APP_URL`); the install guide on the homepage explains how to install the PWA from
  inside the app.

## Requirements

- Node.js **>= 22.23.4** (required by Astro 7) and npm >= 9.6.
- On Windows PowerShell, use `npm.cmd` / `npx.cmd` if the execution policy blocks `npm`.

## Commands

```powershell
cd landing
npm install        # or: npm ci (lockfile-exact)
npm run dev        # local dev server at http://localhost:4321
npm run build      # static production build in landing/dist/
npm run preview    # serve landing/dist/ at http://localhost:4321
```

`npm run build` writes plain HTML/CSS/fonts/images to `dist/` and copies everything in `public/`
(including `_headers` and `robots.txt`). `node_modules/`, `dist/` and `.astro/` are ignored by git.

## Structure

```
landing/
├─ astro.config.mjs          # static output, build.format "file" (/privasi -> privasi.html)
├─ public/
│  ├─ _headers               # Cloudflare Pages security + cache headers
│  ├─ robots.txt
│  ├─ favicon.png            # copied from app/web/favicon.png
│  ├─ icons/                 # Icon-192, Icon-512, apple-touch-icon-180 (from app/web/icons/)
│  ├─ og-image.png           # 1200x630 Open Graph / Twitter card
│  └─ screenshots/           # real Fuel app screenshots, 720w WebP
└─ src/
   ├─ config.ts              # site URL, app URL, contact email, shared meta
   ├─ data/legal.ts          # 4 legal docs adapted from app legal_content.dart
   ├─ styles/global.css      # Fuel tokens + shared components
   ├─ layouts/
   │  ├─ BaseLayout.astro    # <head>, SEO/meta/OG, fonts, skip link
   │  └─ LegalDocLayout.astro
   ├─ components/            # Header, Footer, Phone, Icon, LegalText
   └─ pages/
      ├─ index.astro         # /
      ├─ privasi.astro       # /privasi
      ├─ ketentuan.astro     # /ketentuan
      ├─ disclaimer.astro    # /disclaimer
      ├─ lisensi.astro       # /lisensi
      └─ 404.astro           # dist/404.html
```

### Routes

| Built file | Served at | Notes |
|---|---|---|
| `dist/index.html` | `/` | Homepage: hero, stats, features bento, cara kerja, pasang aplikasi, FAQ, CTA |
| `dist/privasi.html` | `/privasi` | Kebijakan Privasi |
| `dist/ketentuan.html` | `/ketentuan` | Ketentuan Layanan |
| `dist/disclaimer.html` | `/disclaimer` | Disclaimer (includes TKPI working-copy callout) |
| `dist/lisensi.html` | `/lisensi` | Lisensi & Atribusi (includes TKPI license-status callout) |
| `dist/404.html` | `/404.html` | Served automatically by Cloudflare Pages for unknown paths |

`build.format: "file"` is intentional: Cloudflare Pages serves clean `/privasi` URLs from
`privasi.html` without a trailing-slash redirect, and `trailingSlash: "never"` keeps dev/preview
consistent.

## Configuration and environment variables

Defaults live in `src/config.ts`. Every value can be overridden at build time with an environment
variable (in `landing/.env` for local builds, or in the Cloudflare Pages project settings). See
`.env.example`.

| Variable | Default | Used for |
|---|---|---|
| `PUBLIC_APP_URL` | `https://kaloriku.my.id/app` | Every "Buka aplikasi" CTA (header, hero, install guide, CTA band, 404, footer) and install copy |
| `PUBLIC_SITE_URL` | `https://kaloriku.my.id` | Canonical URLs, `og:url`, absolute `og:image` URL; also `site` in `astro.config.mjs` |
| `PUBLIC_CONTACT_EMAIL` | `masrizki87@gmail.com` | Contact address in `/privasi`, `/ketentuan`, `/disclaimer`, `/lisensi` (rendered as a `mailto:` link) |

These are inlined into the static HTML at build time, so changing them requires a rebuild and
redeploy. Do not put secrets in `PUBLIC_*` variables — they end up in the HTML.

### Launch checklist

- [x] `PUBLIC_APP_URL` — live Flutter PWA at `https://kaloriku.my.id/app/` (root serves this landing
      site; `/app/` is the Flutter build with `--base-href /app/`).
- [x] `PUBLIC_SITE_URL` — live landing domain `https://kaloriku.my.id` (`www` redirects to apex).
- [x] `PUBLIC_CONTACT_EMAIL` — `masrizki87@gmail.com` (also used by the app's legal pages).
- [ ] Legal review: the four documents are product copy adapted from
      `app/lib/features/legal/legal_content.dart`, not legal advice. Re-check the
      "Berlaku dan diperbarui 15 Desember 2026" date (`legalUpdatedLabel` in `src/config.ts`) if
      the wording changes, and keep both copies in sync.
- [ ] TKPI working-copy caveat: the homepage stats/footer, `/disclaimer`, `/ketentuan` and
      `/lisensi` state that the catalog uses a TKPI working copy without clear commercial
      redistribution permission and that Kaloriku is not affiliated with Kemenkes RI. Keep these
      notes until written permission is obtained or the dataset is replaced (see
      `THIRD_PARTY_NOTICES.md`). The "37" URT stat comes from `tools/catalog/urt_overrides.json`
      (internal estimates, not nutritionist-reviewed).
- [x] OG image regenerated for the Kaloriku brand (1200×630).
- [ ] If you deploy to Cloudflare Pages instead of Vercel, extend `public/_headers` for the
      `/app/` paths and remove the landing CSP/Permissions-Policy from the app subtree.

## Install guide ("Pasang aplikasi")

The homepage section `#pasang` (linked from the header nav and footer) explains that:

- this landing site is only the marketing/info site, and the installable PWA lives at
  `PUBLIC_APP_URL`;
- on Android/desktop (Chrome/Edge), users open the app and use the browser's "Pasang aplikasi"
  control or **Akun → Aplikasi → Pasang aplikasi** inside the app;
- on iPhone/iPad (Safari), users tap **Bagikan → Tambahkan ke Layar Utama → Tambah** (the same
  steps are available in the app under **Akun → Aplikasi → Pasang aplikasi**);
- after installing, the app runs offline and gets its own home-screen icon.

The landing page has no service worker and never triggers `beforeinstallprompt` — that event only
fires on the PWA's own origin and needs a user gesture, so installation always starts inside the
app. Keep this copy aligned with `app/lib/core/pwa/install_app_tile.dart` and the "Aplikasi"
section of the account page if that flow changes.

## Deploy to Cloudflare Pages

The build output is a static directory (`dist/`) and the repository includes `public/_headers`,
which Astro copies to `dist/_headers`. Nothing here needs Cloudflare credentials until you deploy.

### Git integration (recommended)

1. Push the repository to GitHub/GitLab (the user/coordinator decides on commits and pushes).
2. In the Cloudflare dashboard: **Workers & Pages → Create → Pages → Connect to Git**, pick the
   repository.
3. Build settings:
   - **Root directory:** `landing`
   - **Framework preset:** Astro (or None)
   - **Build command:** `npm run build`
   - **Build output directory:** `dist`
   - **Node version:** set the environment variable `NODE_VERSION=22.23.4` (or a newer 22.x;
     Astro 7 requires Node >= 22.23.4). `package.json` also declares `engines.node`.
4. Environment variables (Production and Preview): `PUBLIC_APP_URL`, `PUBLIC_SITE_URL`,
   `PUBLIC_CONTACT_EMAIL` with the real launch values (use a staging app URL for Preview if
   desired).
5. Deploy, then add the custom domain under **Custom domains** and point DNS at Cloudflare Pages
   (or use the `*.pages.dev` URL first). HTTPS is automatic.
6. Verify after the first deploy: `/`, `/privasi`, `/ketentuan`, `/disclaimer`, `/lisensi` return
   200; an unknown path returns the 404 page; `/robots.txt` and `/og-image.png` resolve;
   `curl -I` shows the security and cache headers from `_headers`.

### Direct upload (manual, optional)

```powershell
cd landing
npm.cmd install
npm.cmd run build
npx.cmd wrangler pages deploy dist --project-name kalori-landing
```

This requires a logged-in Wrangler session; it was not run as part of T0.6.

### `_headers` notes

- Base rule `/*` sets `X-Content-Type-Options`, `X-Frame-Options: DENY`, `Referrer-Policy`,
  `Permissions-Policy`, HSTS, a Content-Security-Policy and `Cache-Control: public, max-age=0,
  must-revalidate` for HTML.
- Cloudflare **joins** repeated headers with commas and applies rules in file order, so narrower
  rules use `! Cache-Control` to detach the base value before setting their own: fingerprinted
  `/_astro/*` is `immutable` for a year; `/screenshots/*`, `/icons/*`, `/favicon.png` and
  `/og-image.png` cache for a week; `/robots.txt` for an hour.
- CSP uses `script-src 'self' 'unsafe-inline'` and `style-src 'self' 'unsafe-inline'` because
  Astro inlines small scoped stylesheets and interactive module scripts (theme toggle, plate
  simulator, tabs, mobile drawer) directly into the static HTML while still blocking external
  origins and frames (`frame-ancestors 'none'`).
- No COOP/COEP headers here: `Cross-Origin-Opener-Policy` / `Cross-Origin-Embedder-Policy` are
  only needed by the Flutter app (`app/web/_headers`) for `sqlite3.wasm`, not by this site.

## Content and design notes

- **Design tokens** follow `app/lib/core/theme/app_tokens.dart` and the Fuel design lab
  (`app/lib/features/dev/design_lab/fuel/`): bone `#F3F0E8`, surface `#FFFDF7`, ink `#12110D`,
  muted `#6B675C`, line `#DED8C8`, lime `#C6F24E`, orange `#FF5A1F` (graphics only, text uses
  `#C2410C`), macro colors protein `#3D7BFF`, carb `#FFB020`, fat `#A86BFF`; dark tokens for the
  footer, offline tile and dark phones.
- **Fonts**: `@fontsource-variable/space-grotesk` (300–700) and
  `@fontsource-variable/plus-jakarta-sans` (200–800), SIL Open Font License 1.1, imported in
  `src/layouts/BaseLayout.astro` and fingerprinted into `/_astro/*.woff2`. Only the Latin subset
  is downloaded by browsers; attribution is on `/lisensi`.
- **Screenshots** in `public/screenshots/` are real app captures resized from 860×1800 to 720w
  WebP: `home-light`, `home-dark` (hero), `riwayat`, `berat` (showcase tile), `onboarding`
  (Cara kerja). `p3-akun.png` is deliberately not used because it shows a test email. `foto` /
  `search` / `scan` screens were not needed for this layout.
- **Legal pages**: copy adapted from `legal_content.dart` with the same substance (privacy,
  terms, disclaimer, licenses). `/disclaimer` and `/lisensi` show a highlighted "Catatan penting"
  callout for the TKPI working-copy / license-status caveat; the footer carries a short summary.
  The page layout adds a sticky table of contents on desktop, breadcrumbs, update-date chip,
  cross-links to the other documents, and turns the contact email into a `mailto:` link.
- **No client JS**: FAQ uses native `<details name="faq">` (exclusive accordion where supported),
  navigation is plain anchor links, and the header nav is hidden below 900px in favour of the
  brand and "Buka aplikasi" CTA. The site honours `prefers-reduced-motion` and has visible
  `:focus-visible` outlines plus a skip link.
- **Images/icons**: favicon and app icons are copied from `app/web/` (`favicon.png`,
  `icons/Icon-192.png`, `icons/Icon-512.png`, `icons/apple-touch-icon-180.png`). The landing site
  does not ship a web app manifest on purpose so visitors do not install the marketing site
  instead of the app.

## Verification checklist

```powershell
cd landing
npm.cmd install
npm.cmd run build
npm.cmd run preview   # in another terminal:
curl.exe -s -o NUL -w "%{http_code} /\n" http://127.0.0.1:4321/
curl.exe -s -o NUL -w "%{http_code} /privasi\n" http://127.0.0.1:4321/privasi
curl.exe -s -o NUL -w "%{http_code} /ketentuan\n" http://127.0.0.1:4321/ketentuan
curl.exe -s -o NUL -w "%{http_code} /disclaimer\n" http://127.0.0.1:4321/disclaimer
curl.exe -s -o NUL -w "%{http_code} /lisensi\n" http://127.0.0.1:4321/lisensi
```

Also check in a browser at 360px, 430px, tablet and desktop widths: no horizontal overflow,
fonts loaded from `/_astro/`, and no console errors or network requests to third-party origins.
