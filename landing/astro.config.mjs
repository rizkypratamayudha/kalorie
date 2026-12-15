// @ts-check
import { defineConfig } from 'astro/config';

// Canonical origin for the landing site.
// TODO(release): placeholder domain — set PUBLIC_SITE_URL at build time (or
// change this fallback) once the final domain is live. Keep in sync with
// src/config.ts, which builds canonical and Open Graph URLs.
const site = process.env.PUBLIC_SITE_URL ?? 'https://kaloriku.my.id';

export default defineConfig({
  site,
  output: 'static',
  // Emit /privasi.html so Cloudflare Pages serves clean /privasi URLs
  // without an extra trailing-slash redirect.
  trailingSlash: 'never',
  build: {
    format: 'file',
  },
  devToolbar: {
    enabled: false,
  },
});
