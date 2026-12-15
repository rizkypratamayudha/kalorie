# Kaloriku

Calorie counter for Indonesian food. Flutter PWA first, native apps later from the same codebase.

**Live:**
- Landing: <https://kaloriku.my.id>
- App (PWA): <https://kaloriku.my.id/app/>

## Status

Fase 0 in progress: repository scaffold, app shell, design system, and the local Supabase stack
are ready. Product and technical decisions live in the planning docs at
`C:\Users\Intikom\.opencode\plan`:

- `prd.md` — product requirements
- `tech-stack.md` — architecture, database, API, sync, PWA
- `implementation-plan.md` — phased tasks and acceptance criteria
- `ui-design.md` — design system and screen specs

## Repository layout

```
calories/
├─ app/            # Flutter app (web PWA now, android/ios later)
├─ landing/        # Astro marketing site (SEO, legal pages)
├─ supabase/       # SQL migrations and Edge Functions
├─ docs/           # project documentation
└─ .github/        # CI workflows
```

## Prerequisites

- Flutter 3.50.x stable (Dart bundled)
- Node.js 22 (landing site)
- Docker Desktop (Supabase local stack)
- Supabase CLI via `npx supabase`
- Git

## Getting started

```powershell
# Flutter app
cd app
flutter pub get
flutter run -d chrome --web-port=3000

# Local Supabase stack
npx supabase start -x storage-api,imgproxy,realtime,logflare,vector,supavisor

# Landing site (Astro, static — Node.js >= 22.23.4)
cd landing
npm install        # or npm ci
npm run dev        # http://localhost:4321
npm run build      # static output in landing/dist/
npm run preview    # serve the production build locally
```

Landing configuration (`PUBLIC_APP_URL`, `PUBLIC_SITE_URL`, `PUBLIC_CONTACT_EMAIL`), placeholders
to replace before launch, and Cloudflare Pages deploy steps (build command `npm run build`,
output directory `dist`) are documented in [`landing/README.md`](landing/README.md).

Deployment guide for both hosts (Cloudflare Pages and Vercel), Supabase Cloud setup, and the
pre-launch security/legal checklist: [`docs/deploy.md`](docs/deploy.md).

The app defaults to the production Supabase Cloud project
(`xdzfklzcfqfclbhovmne.supabase.co`). To point it at another project or the optional local
stack, override the defaults:

```powershell
flutter run -d chrome --web-port=3000 `
  --dart-define=SUPABASE_URL=https://<project>.supabase.co `
  --dart-define=SUPABASE_PUBLISHABLE_KEY=<publishable-key>
```

### Auth in development

- Email/password sign-up and sign-in work out of the box.
- On the production cloud project, email confirmation is currently disabled until SMTP is
  configured; Google Sign-In is enabled.
- For local auth testing, run the optional local Supabase stack below with the dart-define
  overrides; emails land in Mailpit at http://127.0.0.1:54424.

### Local Supabase (optional, development only)

Local services use the 5442x port range so they do not clash with other Supabase projects on
this machine.

| Service | URL / port |
|---|---|
| API | http://127.0.0.1:54421 |
| Database | `postgresql://postgres:postgres@127.0.0.1:54422/postgres` |
| Studio | http://127.0.0.1:54423 |
| Mailpit (email testing) | http://127.0.0.1:54424 |

Run `npx supabase status` to print the local anon/service keys.


## Conventions

- Source code, comments, commits, and repository docs are written in English.
- The product UI is Indonesian (`id-ID`).
- No secrets in the repository. Use `.env` files locally, secrets in Supabase/Cloudflare.
- One task per pull request, following `implementation-plan.md`.
