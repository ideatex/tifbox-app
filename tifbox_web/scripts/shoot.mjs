// Pictures of pages for looking at by eye: node scripts/shoot.mjs <base> <folder> <width> <path...>
import { chromium } from 'playwright-core';
const [base, dir, width, ...paths] = process.argv.slice(2);
const b = await chromium.launch({ channel: process.env.BROWSER_CHANNEL ?? 'chrome' });
const w = +width;
const p = await (await b.newContext({ viewport: { width: w, height: w < 500 ? 812 : w < 900 ? 1100 : 800 }, reducedMotion: 'reduce' })).newPage();
for (const u of paths.map((x) => (x.startsWith('/') ? x : `/${x}`))) {
  await p.goto(base + u, { waitUntil: 'networkidle' });
  await p.evaluate(async () => { for (const i of document.images) i.loading = 'eager'; await Promise.all([...document.images].map((i) => i.decode().catch(() => 0))); });
  await p.screenshot({ path: `${dir}/${w}${u.replace(/\//g, '_')}.png`, fullPage: true });
}
await b.close();
