// After `flutter test tool/staff_live_test.dart` in tifbox_app: does the panel show what the rider and kitchen did in their apps?
// Usage: node tests/run.mjs tdev tests/staff.mjs
import { mkdirSync } from 'node:fs';
import { BASE, launch, serve, signIn } from './lib.mjs';
const server = await serve(), browser = await launch();
const page = await (await browser.newContext({ viewport: { width: 1440, height: 900 } })).newPage();
await signIn(page);
await page.getByRole('heading', { level: 1, name: /Hello/ }).waitFor();
mkdirSync('tests/out', { recursive: true });
let bad = 0;
const see = async (path, name, wants) => {
  await page.goto(BASE + path); await page.waitForLoadState('networkidle'); await page.waitForTimeout(500);
  const t = await page.locator('main').innerText();
  for (const w of wants) { const ok = w.test(t); if (!ok) bad++; console.log(ok ? 'ok  ' : 'FAIL', name, w); }
  await page.screenshot({ path: `tests/out/staff-${name}.png` });
};
await see('/riders/view/?id=a0000000-0000-4000-8000-000000000011', 'rider', [/Off duty/, /25 km/, /Gave change/]);
await see('/boxes/', 'boxes', [/Ramesh Kumar/, /dinner/i, /\b6\b/]);
await browser.close(); server.close();
process.exit(bad ? 1 : 0);
