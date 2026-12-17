import type { APIRoute } from 'astro';
import { siteConfig } from '../config';
import { seoFoods } from '../data/foods';

export const prerender = true;

interface SitemapEntry {
  path: string;
  changefreq: 'weekly' | 'monthly' | 'yearly';
  priority: string;
}

export const GET: APIRoute = () => {
  const today = new Date().toISOString().split('T')[0];

  const entries: SitemapEntry[] = [
    { path: '/', changefreq: 'weekly', priority: '1.0' },
    { path: '/kalkulator-kalori', changefreq: 'monthly', priority: '0.9' },
    { path: '/kalori', changefreq: 'weekly', priority: '0.9' },
    ...seoFoods.map((food) => ({
      path: `/kalori/${food.slug}`,
      changefreq: 'monthly' as const,
      priority: '0.8',
    })),
    { path: '/privasi', changefreq: 'yearly', priority: '0.3' },
    { path: '/ketentuan', changefreq: 'yearly', priority: '0.3' },
    { path: '/disclaimer', changefreq: 'yearly', priority: '0.3' },
    { path: '/lisensi', changefreq: 'yearly', priority: '0.3' },
  ];

  const urlBlocks = entries
    .map((entry) => {
      const loc = entry.path === '/' ? `${siteConfig.siteUrl}/` : `${siteConfig.siteUrl}${entry.path}`;
      return [
        '  <url>',
        `    <loc>${loc}</loc>`,
        `    <lastmod>${today}</lastmod>`,
        `    <changefreq>${entry.changefreq}</changefreq>`,
        `    <priority>${entry.priority}</priority>`,
        '  </url>',
      ].join('\n');
    })
    .join('\n');

  const xml = [
    '<?xml version="1.0" encoding="UTF-8"?>',
    '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">',
    urlBlocks,
    '</urlset>',
    '',
  ].join('\n');

  return new Response(xml, {
    headers: {
      'Content-Type': 'application/xml; charset=utf-8',
    },
  });
};
