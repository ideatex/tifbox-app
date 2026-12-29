// Opens every public page of `dist` in a real browser at three widths and checks
// it: links, headings, titles, sideways scroll, picture loading, console errors.
//   npm run build && node scripts/check-site.mjs [folder for screenshots]
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import { chromium } from 'playwright-core';

const dist = path.resolve('dist');
const shots = process.argv[2];
const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.webp': 'image/webp', '.png': 'image/png', '.jpg': 'image/jpeg', '.woff2': 'font/woff2', '.xml': 'text/xml', '.txt': 'text/plain' };
// Same rules as public/.htaccess.
export const server = http.createServer((req, res) => {
  const p = decodeURIComponent(new URL(req.url, 'http://x').pathname);
  const moved = { '/menu': '/meals', '/support': '/contact', '/app': '/download' }[p];
  if (moved) { res.writeHead(301, { location: moved }); return res.end(); }
  const isFile = (f) => f.startsWith(dist) && fs.existsSync(f) && fs.statSync(f).isFile();
  const f = [path.join(dist, p), path.join(dist, `${p.replace(/\/$/, '')}.html`), p === '/' && path.join(dist, 'index.html'), path.join(dist, 'app.html')].filter(Boolean).find(isFile);
  res.writeHead(200, { 'content-type': TYPES[path.extname(f)] ?? 'application/octet-stream' });
  fs.createReadStream(f).pipe(res);
});
await new Promise((r) => server.listen(0, '127.0.0.1', r));
const base = `http://127.0.0.1:${server.address().port}`;

const browser = await chromium.launch({ channel: process.env.BROWSER_CHANNEL ?? 'chrome' });
const problems = [];
const bad = (where, what) => problems.push(`${where}: ${what}`);
const pages = [...fs.readFileSync(path.join(dist, 'sitemap.xml'), 'utf8').matchAll(/<loc>https:\/\/[^/]+(.*?)<\/loc>/g)].map((m) => m[1] || '/').concat('/open/plans', '/no-such-page');
const known = new Set(pages);
const titles = new Map();

for (const [name, width, height] of [['desktop', 1366, 850], ['tablet', 820, 1100], ['mobile', 375, 780]]) {
  const ctx = await browser.newContext({ viewport: { width, height }, reducedMotion: 'reduce' });
  for (const url of pages) {
    const page = await ctx.newPage();
    page.on('console', (m) => { if (m.type() === 'error') bad(`${name} ${url}`, `console: ${m.text().slice(0, 200)}`); });
    page.on('pageerror', (e) => bad(`${name} ${url}`, `error: ${e.message.slice(0, 300)}`));
    await page.goto(base + url, { waitUntil: 'networkidle' });
    const r = await page.evaluate(async () => {
      for (const i of document.images) { i.loading = 'eager'; }
      await Promise.all([...document.images].map((i) => i.complete || new Promise((d) => { i.onload = i.onerror = d; })));
      const wide = document.documentElement.scrollWidth - document.documentElement.clientWidth;
      const levels = [...document.querySelectorAll('h1,h2,h3')].map((h) => +h.tagName[1]);
      const small = [...document.querySelectorAll('button,.btn,summary,.menu a,input:not([tabindex="-1"]),select')].filter((e) => e.offsetParent && e.getBoundingClientRect().height < 44).map((e) => e.textContent || e.name);
      return { wide, h1: levels.filter((l) => l === 1).length, skip: levels.some((l, i) => i && l - levels[i - 1] > 1), title: document.title, desc: document.querySelector('meta[name=description]')?.content ?? '', robots: document.querySelector('meta[name=robots]')?.content,
        broken: [...document.images].filter((i) => !i.naturalWidth).map((i) => i.src), noAlt: [...document.images].filter((i) => !i.hasAttribute('alt')).length, small,
        links: [...document.querySelectorAll('a[href]')].map((a) => a.getAttribute('href')), text: document.querySelector('main')?.innerText.length ?? 0 };
    });
    const at = `${name} ${url}`;
    if (r.wide > 0) bad(at, `scrolls sideways by ${r.wide}px`);
    if (r.h1 !== 1) bad(at, `${r.h1} h1 headings`);
    if (r.skip) bad(at, 'skips a heading level');
    if (r.broken.length) bad(at, `broken pictures ${r.broken}`);
    if (r.noAlt) bad(at, 'picture without alt');
    if (r.small.length) bad(at, `small touch targets: ${r.small}`);
    for (const l of r.links) if (l.startsWith('/') && !known.has(l.split('?')[0])) bad(at, `dead link ${l}`);
    if (name === 'desktop' && !/^\/(open|no-such)/.test(url)) {
      if (titles.has(r.title)) bad(url, `same title as ${titles.get(r.title)}`); titles.set(r.title, url);
      if (r.title.length > 65) bad(url, `title is ${r.title.length} characters`);
      if (r.desc.length < 50 || r.desc.length > 165) bad(url, `description is ${r.desc.length} characters`);
      if (r.robots !== 'index, follow') bad(url, `robots ${r.robots}`);
      JSON.parse(await page.locator('#ld').textContent());
    } else if (/^\/(open|no-such)/.test(url) && r.robots !== 'noindex') bad(at, 'should be noindex');
    if (shots) await page.screenshot({ path: path.join(shots, `${name}${url.replace(/\//g, '_')}.png`), fullPage: true });
    await page.close();
  }
  await ctx.close();
}

// Pages must read without JavaScript.
const plain = await (await browser.newContext({ javaScriptEnabled: false })).newPage();
for (const url of pages.filter((u) => u !== '/no-such-page' && u !== '/open/plans')) { await plain.goto(base + url); if ((await plain.locator('main').innerText()).length < 150) bad(url, 'nearly empty without JavaScript'); }

// Phone menu, moved addresses, contact form.
const phone = await (await browser.newContext({ viewport: { width: 375, height: 780 } })).newPage();
await phone.goto(`${base}/`, { waitUntil: 'networkidle' });
await phone.getByRole('button', { name: 'Open menu' }).click();
if (shots) await phone.screenshot({ path: path.join(shots, 'mobile_menu.png') });
await phone.locator('#menu').getByRole('link', { name: 'Plans' }).click();
await phone.getByRole('heading', { level: 1, name: 'Tiffin plans and prices' }).waitFor();
if (await phone.locator('#menu').isVisible()) bad('menu', 'stays open after choosing a page');
for (const [from, to] of [['/menu', '/meals'], ['/support', '/contact'], ['/order/location', '/download'], ['/kitchen/abc', '/download'], ['/app', '/download'], ['/login', '/download'], ['/dashboard/admin', '/download']]) { await phone.goto(base + from, { waitUntil: 'networkidle' }); if (new URL(phone.url()).pathname !== to) bad(from, `went to ${phone.url()}`); }

// Plan picker, ordering steps, phone app bar.
await phone.goto(`${base}/`, { waitUntil: 'networkidle' });
const bar = phone.locator('.appbar');
if (await bar.isVisible()) bad('app bar', 'covers the first screen');
await phone.evaluate(() => window.scrollTo(0, 1500));
await bar.getByRole('link', { name: 'Get the app' }).waitFor();
for (const [days, meals, price] of [['A week', 'Lunch or dinner', '₹599'], ['A week', 'Lunch and dinner', '₹1,099'], ['A month', 'Lunch or dinner', '₹2,199'], ['A month', 'Lunch and dinner', '₹3,999'], ['One meal', '', '₹80']]) {
  await phone.getByRole('radio', { name: days }).check();
  if (meals) await phone.getByRole('radio', { name: meals }).check();
  const shown = await phone.locator('.answer .price').innerText();
  if (!shown.endsWith(price)) bad('plan picker', `${days}, ${meals}: ${shown}`);
}
const wide = await (await browser.newContext({ viewport: { width: 1366, height: 850 } })).newPage();
await wide.goto(`${base}/`, { waitUntil: 'networkidle' });
await wide.getByRole('button', { name: 'Pick a kitchen' }).click();
await wide.locator('.steps img[alt*="nearby kitchens"]').waitFor();
await wide.locator('.steps img').first().waitFor({ state: 'hidden' });
// Until a store link is set, nothing may look like a working store button.
if (!process.env.VITE_PLAY_STORE_URL && await wide.locator('a.store').count()) bad('store buttons', 'link without a store address');

const sent = [];
let answer = { status: 200, body: '"TB-1042"' };
await phone.route('**/rest/v1/rpc/submit_support_ticket', (route) => {
  const cors = { 'access-control-allow-origin': '*', 'access-control-allow-headers': '*' };
  if (route.request().method() === 'OPTIONS') return route.fulfill({ status: 200, headers: cors });
  sent.push(route.request().postDataJSON());
  return route.fulfill({ ...answer, contentType: 'application/json', headers: cors });
});
await phone.goto(`${base}/contact`, { waitUntil: 'networkidle' });
await phone.getByLabel('Your name').fill('Test Person');
await phone.getByLabel('Mobile number or email').fill('9000000000');
await phone.getByLabel('Your message').fill('Where is my lunch today?');
answer = { status: 400, body: '{"message":"TOO_MANY","code":"P0001"}' };
await phone.getByRole('button', { name: 'Send message' }).click();
await phone.getByRole('alert').waitFor();
answer = { status: 200, body: '"TB-1042"' };
await phone.getByRole('button', { name: 'Send message' }).click();
await phone.getByText('TB-1042').waitFor();
if (sent.length !== 2 || sent[1].p_source !== 'website' || sent[1].p_topic !== 'order') bad('contact form', JSON.stringify(sent));

await browser.close();
server.close();
console.log(problems.length ? `${problems.length} problems\n${problems.join('\n')}` : `All ${pages.length} pages passed at 3 widths.`);
process.exit(problems.length ? 1 : 0);
