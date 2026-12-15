// Site-wide configuration for the Kalori landing site.
//
// Every value marked TODO(release) is a placeholder that must be replaced (or
// overridden with a PUBLIC_* environment variable at build time) before the
// site goes live. See landing/README.md § "Replace before launch".

const trimTrailingSlash = (value: string) => value.replace(/\/+$/, '');

export const siteConfig = {
  name: 'Kalori',

  /**
   * Public origin of this marketing site. Used for canonical URLs and
   * absolute Open Graph / Twitter image URLs.
   * TODO(release): placeholder domain — replace with the final landing domain
   * or set PUBLIC_SITE_URL at build time.
   */
  siteUrl: trimTrailingSlash(import.meta.env.PUBLIC_SITE_URL ?? 'https://kalori.app'),

  /**
   * URL of the installable Flutter web app (PWA). Every "Buka aplikasi" CTA
   * and the install guide point here; this landing site only markets the app
   * and never triggers a browser install prompt itself.
   * TODO(release): placeholder — replace with the deployed app URL
   * (e.g. https://app.kalori.app) or set PUBLIC_APP_URL at build time.
   */
  appUrl: trimTrailingSlash(import.meta.env.PUBLIC_APP_URL ?? 'https://app.kalori.app'),

  /**
   * Contact address shown in the legal documents.
   * TODO(release): placeholder mailbox — replace with a monitored address on
   * the final domain or set PUBLIC_CONTACT_EMAIL at build time.
   */
  contactEmail: import.meta.env.PUBLIC_CONTACT_EMAIL ?? 'privasi@kalori.app',

  /** Shared "last updated" label for the four legal documents. */
  legalUpdatedLabel: 'Berlaku dan diperbarui 15 Desember 2026',

  locale: 'id_ID',
  ogImage: '/og-image.png',
  ogImageWidth: 1200,
  ogImageHeight: 630,
  ogImageAlt:
    'Tampilan aplikasi Kalori mode terang dan gelap: sisa 620 kkal, grafik makro, dan daftar makanan Indonesia.',
  themeColor: '#C6F24E',
} as const;

export interface NavItem {
  href: string;
  label: string;
}

/**
 * Section anchors on the homepage. Legal pages prefix these with "/".
 * Keep in sync with the section ids in src/pages/index.astro.
 */
export const sectionLinks = {
  fitur: '/#fitur',
  caraKerja: '/#cara-kerja',
  pasang: '/#pasang',
  faq: '/#faq',
} as const;
