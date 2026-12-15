/// <reference types="astro/client" />

interface ImportMetaEnv {
  /** Canonical origin of the landing site, e.g. https://kalori.app */
  readonly PUBLIC_SITE_URL?: string;
  /** URL of the installable Flutter web app (PWA), e.g. https://app.kalori.app */
  readonly PUBLIC_APP_URL?: string;
  /** Monitored contact mailbox shown in the legal pages. */
  readonly PUBLIC_CONTACT_EMAIL?: string;
}

interface ImportMeta {
  readonly env: ImportMetaEnv;
}
