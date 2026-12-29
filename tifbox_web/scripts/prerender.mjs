// Runs after `vite build`. Writes one HTML file per public page, so search
// engines, link previews and slow phones get the full page without waiting for
// JavaScript. Also writes the sitemap, robots.txt, llms.txt and app-link files.
import fs from 'node:fs';
import path from 'node:path';
import { pathToFileURL } from 'node:url';
import { loadEnv } from 'vite';

const dist = path.resolve('dist');
const m = await import(pathToFileURL(path.resolve('build-ssr/entry-prerender.js')).href);
// The pages run only their own scripts and send the contact form only to TIFBOX's own project.
const api = loadEnv('production', process.cwd(), 'VITE_').VITE_SUPABASE_URL;
const csp = ["default-src 'none'", "script-src 'self'", "style-src 'self' 'unsafe-inline'", "font-src 'self' data:", "img-src 'self' data:", `connect-src 'self' ${api ? new URL(api).origin : ''}`.trim(), "base-uri 'none'", "form-action 'self'", "object-src 'none'"].join('; ');
const shell = fs.readFileSync(path.join(dist, 'index.html'), 'utf8').replace('<head>', () => `<head>\n    <meta http-equiv="Content-Security-Policy" content="${csp}" />`);
if (!shell.includes(csp)) throw new Error('No head in index.html');
const esc = (s) => s.replace(/&/g, '&amp;').replace(/"/g, '&quot;').replace(/</g, '&lt;');
const write = (file, text) => { const f = path.join(dist, file); fs.mkdirSync(path.dirname(f), { recursive: true }); fs.writeFileSync(f, text); };

const page = (p, file) => {
  const url = m.SITE + p.path;
  const ld = m.schemaFor(p);
  const head = [
    `<title>${esc(p.title)}</title>`,
    `<meta name="description" content="${esc(p.description)}" />`,
    `<meta name="robots" content="${p.hidden ? 'noindex' : 'index, follow'}" />`,
    `<link rel="canonical" href="${url}" />`,
    '<meta property="og:type" content="website" />', '<meta property="og:site_name" content="TIFBOX" />', '<meta property="og:locale" content="en_IN" />',
    `<meta property="og:title" content="${esc(p.title)}" />`, `<meta property="og:description" content="${esc(p.description)}" />`,
    `<meta property="og:url" content="${url}" />`, `<meta property="og:image" content="${m.SITE}/site/share.jpg" />`,
    '<meta name="twitter:card" content="summary_large_image" />',
    `<script type="application/ld+json" id="ld">${JSON.stringify(ld ?? {}).replace(/</g, '\\u003c')}</script>`,
  ].join('\n    ');
  write(file, shell.replace(/<!--head-->[\s\S]*<!--\/head-->/, () => head).replace('<div id="root"></div>', () => `<div id="root" data-page="${p.path}">${m.render(p.path)}</div>`));
};

// The empty page behind unknown addresses.
write('app.html', shell);
for (const p of m.PAGES) page(p, p.path === '/' ? 'index.html' : `${p.path.slice(1)}.html`);

const listed = m.PAGES.filter((p) => !p.hidden);
write('sitemap.xml', `<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n${listed.map((p) => `  <url><loc>${m.SITE}${p.path}</loc></url>`).join('\n')}\n</urlset>\n`);
write('robots.txt', `User-agent: *\nAllow: /\n\nSitemap: ${m.SITE}/sitemap.xml\n`);
write('llms.txt', `# TIFBOX\n\n> Tiffin service in Jaipur, India. Customers use a mobile app to choose a home or small local kitchen, a thali type and a trial, weekly or monthly plan. Payment is cash on delivery, or UPI to the kitchen.\n\n- Phone and WhatsApp: ${m.PHONE}\n- Email: ${m.EMAIL}\n\n## Guide prices (from, Student Thali; the app shows the exact price)\n\n${m.PLANS.map((x) => `- ${x.name}: ₹${x.price} for ${x.meals} ${x.meals === 1 ? 'meal' : 'meals'}`).join('\n')}\n\n## Pages\n\n${listed.map((p) => `- [${p.name}](${m.SITE}${p.path}): ${p.description}`).join('\n')}\n\n## Questions\n\n${m.FAQS.map((f) => `### ${f.q}\n${f.a}`).join('\n\n')}\n`);

// Links open the app only when these name the real signing keys, so a file is
// written only when the key is given.
const sha = (process.env.ANDROID_CERT_SHA256 ?? '').split(',').map((s) => s.trim()).filter(Boolean);
if (sha.some((s) => !/^([0-9A-F]{2}:){31}[0-9A-F]{2}$/i.test(s))) throw new Error('ANDROID_CERT_SHA256 is not a SHA-256 fingerprint');
if (sha.length) write('.well-known/assetlinks.json', JSON.stringify([{ relation: ['delegate_permission/common.handle_all_urls'], target: { namespace: 'android_app', package_name: m.ANDROID_PACKAGE, sha256_cert_fingerprints: sha } }], null, 2));
const ios = process.env.IOS_APP_ID;
if (ios) write('.well-known/apple-app-site-association', JSON.stringify({ applinks: { details: [{ appIDs: [ios], components: [{ '/': '/open/*' }, { '/': '/open' }] }] } }, null, 2));

fs.rmSync(path.resolve('build-ssr'), { recursive: true });
console.log(`Prerendered ${m.PAGES.length} pages. App links: Android ${sha.length ? 'on' : 'off'}, iOS ${ios ? 'on' : 'off'}.`);
