// After `vite build`: make GitHub Pages friendly output.
//  - 404.html = copy of index.html (SPA deep-link fallback)
//  - per-route folders with meta-only shells (title/description/canonical) for crawlers
//  - sitemap.xml + robots.txt using SITE_URL (optional) 
import { readFileSync, writeFileSync, mkdirSync, existsSync } from 'node:fs';
import { join } from 'node:path';

const dist = new URL('../dist/', import.meta.url).pathname;
const base = (process.env.VITE_BASE_PATH || '/').replace(/\/?$/, '/');
const site = (process.env.SITE_URL || '').replace(/\/$/, ''); // e.g. https://user.github.io  (no path)
const html = readFileSync(join(dist, 'index.html'), 'utf8');
writeFileSync(join(dist, '404.html'), html);

const routes = [
  ['grocery', 'Grocery delivery in 847401 | Easy Mart', 'Order daily grocery from local shops in Andhra, Dakhjari, Palar and Thadhi (PIN 847401).'],
  ['food', 'Food delivery in 847401 | Easy Mart', 'Order from local restaurants in Andhra, Dakhjari, Palar and Thadhi (PIN 847401).'],
  ['print', 'Print and photo ordering in 847401 | Easy Mart', 'Upload documents and photos privately and get them printed by a local print shop (PIN 847401).'],
  ['apply', 'Become a seller, restaurant, print shop or rider | Easy Mart', 'Apply to join Easy Mart as a partner in PIN 847401.'],
];
const esc = (s) => s.replace(/&/g, '&amp;').replace(/"/g, '&quot;').replace(/</g, '&lt;');
for (const [slug, title, desc] of routes) {
  let h = html.replace(/<title>.*?<\/title>/, `<title>${esc(title)}</title>`)
    .replace(/(<meta name="description" content=")[^"]*(")/, `$1${esc(desc)}$2`)
    .replace(/(<meta property="og:title" content=")[^"]*(")/, `$1${esc(title)}$2`)
    .replace(/(<meta property="og:description" content=")[^"]*(")/, `$1${esc(desc)}$2`);
  if (site) h = h.replace('</head>', `<link rel="canonical" href="${site}${base}${slug}" /></head>`);
  mkdirSync(join(dist, slug), { recursive: true });
  writeFileSync(join(dist, slug, 'index.html'), h);
}
if (site) {
  const urls = ['', ...routes.map((r) => r[0])].map((s) => `  <url><loc>${site}${base}${s}</loc></url>`).join('\n');
  writeFileSync(join(dist, 'sitemap.xml'), `<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n${urls}\n</urlset>\n`);
  writeFileSync(join(dist, 'robots.txt'), `User-agent: *\nAllow: /\nDisallow: ${base}admin\nDisallow: ${base}partner\nDisallow: ${base}rider\nDisallow: ${base}account\nDisallow: ${base}cart\nDisallow: ${base}orders\nSitemap: ${site}${base}sitemap.xml\n`);
} else if (!existsSync(join(dist, 'robots.txt'))) {
  writeFileSync(join(dist, 'robots.txt'), 'User-agent: *\nDisallow: /admin\nDisallow: /partner\nDisallow: /rider\nDisallow: /account\n');
}
console.log('postbuild ok');
