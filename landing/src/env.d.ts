/// <reference types="astro/client" />

interface ImportMetaEnv {
  /** Canonical origin of the landing site, e.g. https://kaloriku.my.id */
  readonly PUBLIC_SITE_URL?: string;
  /** URL of the installable Flutter web app (PWA), e.g. https://kaloriku.my.id/app */
  readonly PUBLIC_APP_URL?: string;
  /** Contact address shown in the legal pages. */
  readonly PUBLIC_CONTACT_EMAIL?: string;
  /** Optional Google Search Console verification meta tag content. */
  readonly PUBLIC_GOOGLE_SITE_VERIFICATION?: string;
  /** Optional Bing Webmaster verification meta tag content. */
  readonly PUBLIC_BING_SITE_VERIFICATION?: string;
}

interface ImportMeta {
  readonly env: ImportMetaEnv;
}
