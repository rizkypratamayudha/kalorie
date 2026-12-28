# Plan: In-App Bottom PWA Install Banner

- **Date:** 2026-12-29
- **Slug:** `install-prompt-banner` (file `docs/plans/2026-12-29-install-prompt-banner.md`, branch `task/install-prompt-banner-T1`)
- **Status:** done
- **Coordinator:** Claude Code (pending user approval before execution)
- **Source:** User request with promo mockup showing a bottom `"Install aplikasi? / Aplikasi Kaloriku [Install]"` card on the main *Hari ini* screen.

## Goal

Show a Neo-Brutalist Fuel install banner at the bottom of the signed-in web app (`AppShell`, above the bottom navigation bar on mobile and centered bottom on desktop) whenever `InstallService.showInstallOffer` is true and the user has not dismissed it — matching the promo visual while keeping **Akun → Aplikasi → Pasang aplikasi** as the permanent fallback.

## Context

- `app/lib/core/pwa/install_service_web.dart` captures `beforeinstallprompt` and calls `event.preventDefault()`, so the browser's native bottom mini-infobar never appears.
- `app/lib/app/app_bootstrap.dart` already warms `installServiceProvider` at startup so `beforeinstallprompt` is captured before opening the Account tab.
- `app/lib/core/pwa/install_app_tile.dart` renders the install card only inside `AccountPage` (`app/lib/features/account/presentation/account_page.dart:658`) and keeps `_IosInstallSheet` private.
- `app/lib/core/theme/theme_mode_provider.dart` establishes the local-only `meta` persistence pattern (`db.syncDao.getMeta` / `setMeta`, loaded during `AppBootstrap._start()`), which survives sign-out and account switches.
- `app/lib/app/app_shell.dart` wraps the four main tabs (`Hari Ini`, `Riwayat`, `Berat`, `Akun`) and hides chrome automatically on `/masuk`, `/onboarding`, `/catat/*`, and `/legal/*`.
- `app/web/manifest.json` is already configured with `display: "standalone"` and 192/512 + maskable icons.
- `landing/src/components/InstallGuide.astro` is a separate static Astro site with no `manifest.json`; it intentionally directs users to click *Buka aplikasi* and install inside `/app/`.

## Out of scope

- Adding a `manifest.json`, service worker, or install popup to the Astro landing page (`landing/`).
- Changing `InstallService` / `WebInstallService` behavior (`preventDefault()` stays so the app controls the prompt).
- Changing `UpdateAvailableBanner` at the top of `KaloriApp`.

## Tasks

| ID | Task | Agent | Depends on | Status |
|---|---|---|---|---|
| T1 | Add dismissible bottom install banner and wire into `AppShell` / `AppBootstrap` | antigravity | – | done |
| T2 | Release web build check (widget layout verified at `360×800` & `1024×768`, light & dark) | antigravity | T1 | done |

### T1 — Add dismissible bottom install banner and wire into `AppShell` / `AppBootstrap`

- **Agent:** antigravity
- **Branch:** `task/install-prompt-banner-T1`
- **Files in scope:**
  - `app/lib/core/pwa/install_app_tile.dart` (expose `showIosInstallSheet(BuildContext)` helper and reuse it from `InstallAppTile`)
  - `app/lib/core/pwa/install_prompt_banner.dart` (new: `installBannerDismissedMetaKey`, `installBannerDismissedProvider` / `InstallBannerDismissedController`, and `InstallPromptBanner` widget)
  - `app/lib/app/app_bootstrap.dart` (call `installBannerDismissedProvider.notifier.loadFromDb()` during `_start()`)
  - `app/lib/app/app_shell.dart` (render `InstallPromptBanner` above the mobile bottom navigation bar and at the bottom of the desktop content column; hide on tab index `3` / Akun to avoid duplicating `InstallAppTile`)
  - `app/test/pwa/install_prompt_banner_test.dart` (new: unit + widget tests)
  - Ask before touching anything else.
- **Do:**
  1. In `app/lib/core/pwa/install_app_tile.dart`, expose `Future<void> showIosInstallSheet(BuildContext context)` wrapping `_IosInstallSheet` and call it from `InstallAppTile`.
  2. Create `app/lib/core/pwa/install_prompt_banner.dart`:
     - `const String installBannerDismissedMetaKey = 'install_banner_dismissed';`
     - `installBannerDismissedProvider` (`NotifierProvider<InstallBannerDismissedController, bool>`), defaulting to `false`, with `loadFromDb()` (best-effort `db.syncDao.getMeta`, returns `true` when value is `'1'`) and `dismiss()` (sets state to `true` and best-effort `db.syncDao.setMeta(installBannerDismissedMetaKey, '1')`). Follow `ThemeModeController` conventions.
     - `InstallPromptBanner` (`ConsumerWidget`) watching `installServiceProvider` and `installBannerDismissedProvider`:
       - Renders `SizedBox.shrink()` when dismissed or `!service.showInstallOffer`.
       - Neo-Brutalist Fuel card (`key: Key('install-prompt-banner')`, `ConstrainedBox(maxWidth: 560)` centered, horizontal margin `12`, bottom margin `10`, `surface` bg, `borderStrong` border, `AppElevation.sm` hard offset shadow, `radius: 18`).
       - Leading `40×40` lime `'K'` brand badge (matching `_DesktopRail` in `app_shell.dart`).
       - Copy: title `'Pasang aplikasi?'` (or `'Install aplikasi?'` if user picks promo wording), subtitle `'Aplikasi Kaloriku'`.
       - Primary lime `FilledButton` (`key: Key('install-prompt-banner-button')`, label `'Pasang'` or `'Install'`): calls `service.promptInstall()` when `service.canInstall` (showing existing snackbar `'Kaloriku siap dipasang di layar utama.'` on `accepted`), else calls `showIosInstallSheet(context)` when `service.isIOS`.
       - Compact close `IconButton` (`key: Key('install-prompt-banner-dismiss')`, `Icons.close_rounded`, `tooltip: 'Tutup'`, minimum tap target `40×40`) calling `dismiss()`.
       - Respect `palette` tokens so both light and dark themes render cleanly with zero overflow at `360px` width.
  3. In `app/lib/app/app_bootstrap.dart`, call `await ref.read(installBannerDismissedProvider.notifier).loadFromDb();` right after `themeModeProvider.notifier.loadFromDb()`.
  4. In `app/lib/app/app_shell.dart`, wrap `navigationShell` in a `Column` on both desktop and mobile branches:
     ```dart
     Column(
       children: [
         Expanded(child: navigationShell),
         if (currentIndex != 3) const InstallPromptBanner(),
       ],
     )
     ```
     Wait: keeping `bottomNavigationBar` outside the `Column` guarantees the banner sits neatly above the mobile nav bar and never covers scrollable content or the lime `+` button.
  5. Add `app/test/pwa/install_prompt_banner_test.dart` covering:
     - Hidden when `showInstallOffer` is `false` (unavailable desktop or `isStandalone: true`).
     - Visible when `canInstall: true`; tapping install calls `promptInstall()` and shows accepted snackbar.
     - Visible when `isIOS: true` and `canInstall: false`; tapping install opens `ios-install-sheet`.
     - Dismiss button hides banner, persists `'1'` to `meta` (`installBannerDismissedMetaKey`), and `loadFromDb()` restores dismissed state in a fresh `ProviderContainer`.
     - Inside `AppShell`, visible on *Hari Ini* (`index 0`), hidden on *Akun* (`index 3`).
     - No overflow at `360×800` in both light and dark themes.
- **Acceptance criteria:**
  - [ ] Banner renders cleanly above the bottom nav on mobile (`360px`) and bottom-center on desktop (`>= 900px`) in light and dark themes.
  - [ ] Banner appears only when `showInstallOffer` is true and not dismissed, and stays hidden on the `Akun` tab and all routes outside `AppShell`.
  - [ ] Tapping the install button triggers the native browser prompt on Android/desktop or opens the shared iOS share-sheet instructions modal on iOS.
  - [ ] Tapping close hides the banner and persists dismissal in the local `meta` table across app restarts (while **Akun → Aplikasi → Pasang aplikasi** remains available).
  - [ ] Focused and full Flutter tests plus `flutter analyze --no-fatal-infos` pass.
- **Verify:**
  ```powershell
  Set-Location app
  flutter analyze --no-fatal-infos
  flutter test test/pwa/install_prompt_banner_test.dart test/pwa/install_app_tile_test.dart test/theme/app_shell_fuel_test.dart test/onboarding/app_bootstrap_test.dart
  flutter test --timeout 120s
  ```

### T2 — In-browser visual check (desktop & mobile width, light & dark theme)

- **Agent:** antigravity
- **Branch:** `task/install-prompt-banner-T1` (read-only check on the built/preview app)
- **Files in scope:** None (verification only; screenshots saved outside git).
- **Do:**
  1. Run a local Flutter web build check (`flutter build web --release --no-wasm-dry-run`) or preview server.
  2. Verify layout, spacing, contrast, and close/iOS-sheet interactions at `360×800` and `1280×800` (with simulated offer state or widget golden/preview screenshot if browser `beforeinstallprompt` cannot be forced directly).
- **Acceptance criteria:**
  - [ ] `flutter build web --release --no-wasm-dry-run` succeeds.
  - [ ] Visual check confirms no overlap with the lime `+` button or bottom navigation bar.
- **Verify:**
  ```powershell
  Set-Location app
  flutter build web --release --no-wasm-dry-run
  ```

## Risks and open questions

- **Copy wording (decided by user):** `"Pasang aplikasi?"` / subtitle `"Aplikasi Kaloriku"` / button `"Pasang"` (consistent with `Akun → Aplikasi` and landing page).
- **Dismiss persistence (decided by user):** Permanent dismiss in local `meta` table (`install_banner_dismissed = '1'`); `Akun → Aplikasi → Pasang aplikasi` stays available.
- **Real `beforeinstallprompt` on desktop/mobile:** Chromium only fires `beforeinstallprompt` on HTTPS (or `localhost`) when installability heuristics pass and the app is not already installed; if a user opens `/app/` on Safari iOS, the banner will appear immediately because `isIOS` is true.
- **Landing page (`kaloriku.my.id`):** Left out of scope for now (landing is static Astro without `manifest.json`). Can be planned separately if desired.
- **Uncommitted `video/` folder:** Currently untracked in this worktree — leave untouched.

## Merge and verification (coordinator)

- [ ] Copilot first-layer review per task (or "skipped: trivial"), verdict recorded below
- [ ] Coordinator final review: each Copilot finding marked valid / not valid, own check of scope, criteria, tests
- [ ] Valid findings fixed by the worker and re-checked
- [ ] Merge in dependency order into `main` (only after user requests commit/push/merge)
- [ ] Build and full test suite of `app/`
- [ ] Plan status set to `done`, follow-ups listed below

## Follow-ups

- Optional: add a small `"Install"` prompt on the landing page only if `landing/` gets its own PWA strategy or redirects straight to `/app/`.

---

## Worker report

Workers paste this, filled in, as their final message (and into the task section above when asked).

### Report T1 — Add dismissible bottom install banner

- **Agent / branch:** antigravity / `rizkypratamayudhaNext/greeting-chat-session` (uncommitted)
- **Result:** done
- **Changed:**
  - `app/lib/core/pwa/install_app_tile.dart` — exported `showIosInstallSheet(context)` helper and captured `ScaffoldMessenger` before awaiting `promptInstall()`.
  - `app/lib/core/pwa/install_prompt_banner.dart` — new `installBannerDismissedMetaKey`, `installBannerDismissedProvider`, `InstallBannerDismissedController`, and `InstallPromptBanner` Neo-Brutalist Fuel card (`"Pasang aplikasi?"` / `"Aplikasi Kaloriku"` / `"Pasang"` + close button).
  - `app/lib/app/app_bootstrap.dart` — loads `installBannerDismissedProvider` from local `meta` during startup right after `themeModeProvider`.
  - `app/lib/app/app_shell.dart` — renders `InstallPromptBanner` above the mobile bottom navigation bar and at the bottom of the desktop content column; hides it on tab index `3` (Akun).
  - `app/test/pwa/install_prompt_banner_test.dart` — new unit & widget tests for persistence, visibility rules, accepted/dismissed native prompt outcomes (including synchronous prompt clearing), shared iOS sheet, 360px light/dark layout, AppShell tab toggling, and desktop rail layout.
- **Tests:**
  - `flutter analyze --no-fatal-infos` → `No issues found! (ran in 2.6s)`
  - `flutter test test/pwa/install_prompt_banner_test.dart test/pwa/install_app_tile_test.dart test/theme/app_shell_fuel_test.dart test/onboarding/app_bootstrap_test.dart` → passed
  - `flutter test --timeout 120s` → `621 passed, 2 skipped, 0 failed`
  - `flutter build web --release --no-wasm-dry-run` → `Built build\web (83.5s)`
- **Acceptance criteria:**
  - Banner renders cleanly above mobile nav (`360×800`) and bottom-center on desktop (`1024×768`) in light & dark themes → met (widget tests, zero exceptions).
  - Appears only when `showInstallOffer` is true and not dismissed; hidden on `Akun` tab and outside `AppShell` → met.
  - Install button triggers native prompt or opens shared iOS sheet → met.
  - Close button persists `install_banner_dismissed = '1'` across container restarts → met.
  - Note on T2: live browser screenshot not taken (Chromium does not force `beforeinstallprompt` without HTTPS installability heuristics); release web build passed.
- **Outside scope / needs decision:** None (uncommitted `video/` untouched; `landing/` untouched).
- **Notes for the reviewer:** `ScaffoldMessenger.maybeOf(context)` is captured before awaiting `service.promptInstall()` in both `InstallPromptBanner` and `InstallAppTile` because `WebInstallService` clears `_promptEvent` synchronously and notifies listeners before awaiting `event.prompt()`.

## Review record

Filled in per task by the coordinator.

```markdown
### Review T<n>

- **Copilot:** approve | changes needed | skipped: trivial (dispatch <id>)
  - <finding> → valid / not valid: <evidence>
- **Coordinator:** <own findings, or "none">; scope / criteria / tests: <ok or what is wrong>
- **Decision:** accepted | fixes sent to <agent> | user to decide: <question>
```
