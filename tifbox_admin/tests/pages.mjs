// Opens every page at desktop, tablet and phone width. Fails on console errors, failed requests, sideways scrolling, tiny text or unnamed controls.
import { mkdirSync } from 'node:fs';
import { API, BASE, launch, serve, signIn } from './lib.mjs';
const shots = process.argv.includes('--shots');
const SIZES = [['desktop', 1440, 900], ['tablet', 820, 1100], ['phone', 390, 844]];
const server = await serve(), browser = await launch();
let bad = 0, n = 0;
const token = (await (await fetch(`${API}/auth/v1/token?grant_type=password`, { method: 'POST', body: JSON.stringify({ email: 'admin@dev.local', password: 'Tifbox-dev-1' }) })).json()).access_token;
const one = async (q) => (await (await fetch(`${API}/rest/v1/${q}`, { headers: { authorization: `Bearer ${token}` } })).json())[0].id;
const order = await one('orders?select=id&status=eq.PREPARING&limit=1'), customer = await one('profiles?select=id&email=eq.customer4@dev.local'), kitchen = await one('vendors?select=id&name=eq.Annapurna Rasoi'), rider = await one('profiles?select=id&email=eq.rider1@dev.local');
const PATHS = ['/', '/orders/', `/orders/view/?id=${order}`, '/deliveries/', '/subscriptions/', '/support/', '/customers/', `/customers/view/?id=${customer}`, ...['plans', 'wallet', 'addresses', 'messages', 'support', 'reviews'].map((t) => `/customers/view/?id=${customer}&tab=${t}`), '/kitchens/', '/kitchens/new/', `/kitchens/view/?id=${kitchen}`, ...['outlets', 'meals', 'photos', 'holds', 'payouts'].map((t) => `/kitchens/view/?id=${kitchen}&tab=${t}`), '/riders/', `/riders/view/?id=${rider}`, '/boxes/', '/payments/', '/payments/?tab=due', '/payments/?tab=upi', '/payments/?tab=records', '/payouts/', '/wallet/', '/pay-later/', '/pay-later/?tab=unpaid', '/pay-later/?tab=credits', '/plans/', '/meals/', '/meals/?tab=types', '/areas/', '/coupons/', '/messages/', '/reviews/', '/referrals/', '/reports/', ...['kitchens', 'riders', 'plans', 'cooking'].map((t) => `/reports/?tab=${t}`), '/settings/', '/team/', '/activity/', '/orders/view/?id=nope', '/orders/view/?id=00000000-0000-4000-8000-000000000000'];
if (shots) mkdirSync('tests/out', { recursive: true });
for (const [name, width, height] of SIZES) {
  const page = await (await browser.newContext({ viewport: { width, height }, hasTouch: name === 'phone' })).newPage();
  let errors = [];
  page.on('console', (m) => { if (['error', 'warning'].includes(m.type())) errors.push(m.text()); });
  page.on('pageerror', (e) => errors.push(e.message));
  page.on('response', (r) => { if (r.status() >= 400 && !r.url().includes('tifbox.in')) errors.push(`${r.status()} ${r.url().slice(0, 160)}`); });
  await signIn(page);
  await page.getByRole('heading', { level: 1, name: /Hello/ }).waitFor();
  for (const path of PATHS) {
    errors = []; n++;
    await page.goto(BASE + path);
    await page.locator('main h1, main .empty strong').first().waitFor();
    await page.waitForLoadState('networkidle', { timeout: 6000 }).catch(() => {});
    await page.locator('.loading').first().waitFor({ state: 'detached', timeout: 8000 }).catch(() => errors.push('still loading'));
    errors.push(...await page.evaluate(() => {
      const out = [], w = document.documentElement;
      if (w.scrollWidth > w.clientWidth) out.push(`page scrolls sideways by ${w.scrollWidth - w.clientWidth}px`);
      const seen = (e) => e.getClientRects().length > 0;
      for (const e of document.querySelectorAll('button, a, input, select, textarea')) if (seen(e) && !(e.textContent.trim() || e.getAttribute('aria-label') || e.labels?.length || e.querySelector('img[alt]'))) out.push(`no name: ${e.outerHTML.slice(0, 90)}`);
      for (const e of document.querySelectorAll('main *')) if (e.childElementCount === 0 && e.textContent.trim() && seen(e) && parseFloat(getComputedStyle(e).fontSize) < 12) { out.push(`small text: ${e.textContent.slice(0, 30)}`); break; }
      if (document.querySelector('main [role=alert]')) out.push(`message: ${document.querySelector('main [role=alert]').textContent}`);
      if (document.querySelectorAll('h1').length > 1) out.push('two h1');
      const main = document.querySelector('main').getBoundingClientRect();
      for (const c of document.querySelectorAll('main .card, main .figures')) if (c.getBoundingClientRect().right > main.right + 1) out.push('card wider than page');
      return out;
    }));
    errors = errors.filter((e) => !/tifbox\.in|ERR_NAME_NOT|favicon/.test(e));
    if (errors.length) { bad++; console.log(`FAIL ${name} ${path}\n   ${[...new Set(errors)].join('\n   ')}`); }
    if (shots) await page.screenshot({ path: `tests/out/${name}-${path.replace(/[^a-z]+/gi, '_').slice(0, 40)}${path.match(/tab=\w+/)?.[0] ?? ''}.png`, fullPage: name !== 'desktop' });
  }
}
await browser.close(); server.close();
console.log(`${n - bad} of ${n} page views passed`);
process.exit(bad ? 1 : 0);
