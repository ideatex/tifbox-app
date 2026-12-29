// Shared by the browser tests: serves the built panel and drives Chrome.
import { existsSync, readFileSync, statSync } from 'node:fs';
import http from 'node:http';
import { extname, join, normalize } from 'node:path';
import { fileURLToPath } from 'node:url';
import { chromium } from 'playwright-core';

export const ROOT = fileURLToPath(new URL('..', import.meta.url));
const DIR = join(ROOT, process.env.PANEL_DIR ?? '.next-test');
export const BASE = 'http://127.0.0.1:5191';
export const API = 'http://127.0.0.1:54321';
const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.png': 'image/png', '.webp': 'image/webp', '.woff2': 'font/woff2', '.txt': 'text/plain' };
/** The headers from scripts/flatten.mjs. The rest of the policy is in the pages themselves, so the tests also prove that it does not break the panel. */
const HEADERS = {
  'content-security-policy': "frame-ancestors 'none'",
  'x-content-type-options': 'nosniff', 'x-frame-options': 'DENY', 'referrer-policy': 'same-origin',
};
export const serve = () => new Promise((ok) => {
  const s = http.createServer((req, res) => {
    let p = normalize(decodeURIComponent(new URL(req.url, BASE).pathname)).replace(/^[\\/]+/, '');
    let f = join(DIR, p);
    if (existsSync(f) && statSync(f).isDirectory()) f = join(f, 'index.html');
    const found = f.startsWith(DIR) && existsSync(f);
    if (!found) f = join(DIR, '404.html');
    res.writeHead(found ? 200 : 404, { ...HEADERS, 'content-type': TYPES[extname(f)] ?? 'application/octet-stream' });
    res.end(readFileSync(f));
  }).listen(5191, '127.0.0.1', () => ok(s));
});
export const launch = () => chromium.launch({ channel: 'chrome' });
export async function signIn(page, email = 'admin@dev.local', password = 'Tifbox-dev-1') {
  await page.goto(BASE);
  await page.getByLabel('Email').fill(email);
  await page.getByLabel('Password').fill(password);
  await page.getByRole('button', { name: 'Sign in' }).click();
}
