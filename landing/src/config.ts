// Site-wide configuration for the Kaloriku landing site.
//
// All values can be overridden with PUBLIC_* environment variables at build
// time; the defaults point at the live domain (kaloriku.my.id).

const trimTrailingSlash = (value: string) => value.replace(/\/+$/, '');

export const siteConfig = {
  name: 'Kaloriku',

  /**
   * Public origin of this marketing site. Used for canonical URLs and
   * absolute Open Graph / Twitter image URLs. Override with PUBLIC_SITE_URL.
   */
  siteUrl: trimTrailingSlash(
    import.meta.env.PUBLIC_SITE_URL ?? 'https://kaloriku.my.id',
  ),

  /**
   * URL of the installable Flutter web app (PWA), served under `/app/` on the
   * same domain. Every "Buka aplikasi" CTA and the install guide point here.
   * Override with PUBLIC_APP_URL.
   */
  appUrl: trimTrailingSlash(
    import.meta.env.PUBLIC_APP_URL ?? 'https://kaloriku.my.id/app',
  ),

  /**
   * Contact address shown in the legal documents. Override with
   * PUBLIC_CONTACT_EMAIL.
   */
  contactEmail:
    import.meta.env.PUBLIC_CONTACT_EMAIL ?? 'masrizki87@gmail.com',

  /** Shared "last updated" label for the four legal documents. */
  legalUpdatedLabel: 'Berlaku dan diperbarui 15 Desember 2026',

  locale: 'id_ID',
  ogImage: '/og-image.png',
  ogImageWidth: 1200,
  ogImageHeight: 630,
  ogImageAlt:
    'Kartu pratinjau Kaloriku bergaya Neo-Brutalist dengan tampilan aplikasi mode terang dan gelap: sisa 620 kkal, makro harian, serat, dan daftar sarapan Indonesia.',
  themeColor: '#C6F24E',

  /** Optional Search Console & Bing Webmaster verification tokens. */
  googleSiteVerification: (
    import.meta.env.PUBLIC_GOOGLE_SITE_VERIFICATION ?? ''
  ).trim(),
  bingSiteVerification: (
    import.meta.env.PUBLIC_BING_SITE_VERIFICATION ?? ''
  ).trim(),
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
  demo: '/#demo',
  kalkulator: '/kalkulator-kalori',
  kalori: '/kalori',
  caraKerja: '/#cara-kerja',
  pasang: '/#pasang',
  faq: '/#faq',
} as const;
