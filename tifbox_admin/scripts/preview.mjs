// Shows the finished panel (the folder "out", connected to the real project) on this computer only.
import http from 'node:http';
import { existsSync, readFileSync, statSync } from 'node:fs';
import { extname, join, normalize, resolve, sep } from 'node:path';

const DIR = resolve('out');
const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.png': 'image/png', '.webp': 'image/webp', '.svg': 'image/svg+xml', '.ico': 'image/x-icon', '.woff2': 'font/woff2', '.txt': 'text/plain', '.json': 'application/json' };
http.createServer((req, res) => {
  let f = DIR;
  try { f = join(DIR, normalize(decodeURIComponent(new URL(req.url, 'http://x').pathname))); } catch { /* a broken address shows the 404 page */ }
  if (existsSync(f) && statSync(f).isDirectory()) f = join(f, 'index.html');
  const found = f.startsWith(DIR + sep) && existsSync(f);
  if (!found) f = join(DIR, '404.html');
  res.writeHead(found ? 200 : 404, { 'content-type': TYPES[extname(f)] ?? 'application/octet-stream', 'cache-control': 'no-store' });
  res.end(readFileSync(f));
}).listen(5192, '127.0.0.1', () => console.log('Live panel on http://127.0.0.1:5192'));
