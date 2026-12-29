// On Windows, Next.js writes prefetch files as "__next.orders/__PAGE__.txt", but the browser asks for
// "__next.orders.__PAGE__.txt" (the name Linux builds use). This renames them. It does nothing on Linux.
import { existsSync, readdirSync, readFileSync, renameSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { createHash } from 'node:crypto';
import nextEnv from '@next/env';
const root = process.env.DIST_DIR || 'out';
let n = 0;
const collect = (dir, name, to) => { for (const f of readdirSync(dir)) { const p = join(dir, f), as = `${name}.${f}`; if (statSync(p).isDirectory()) collect(p, as, to); else { renameSync(p, join(to, as)); n++; } } };
const walk = (dir) => { for (const f of readdirSync(dir)) { const p = join(dir, f); if (!statSync(p).isDirectory()) continue; if (f.startsWith('__next.')) { collect(p, f, dir); rmSync(p, { recursive: true }); } else walk(p); } };
if (!existsSync(join(root, 'index.html'))) throw new Error(`No exported site in ${root}`);
walk(root);

// Content security policy: the panel runs only its own scripts and talks only to its own Supabase project. Should a
// foreign script ever get into a page, it neither starts nor can it send the sign-in anywhere.
nextEnv.loadEnvConfig(process.cwd(), false);
const api = process.env.NEXT_PUBLIC_SUPABASE_URL ? new URL(process.env.NEXT_PUBLIC_SUPABASE_URL).origin : '';
const policy = (hashes) => ["default-src 'none'", `script-src 'self' ${hashes}`.trim(), "style-src 'self' 'unsafe-inline'", "font-src 'self'", `img-src 'self' data: blob: https: ${api}`.trim(), `connect-src 'self' ${api} ${api.replace(/^http/, 'ws')}`.trim(), "manifest-src 'self'", "base-uri 'none'", "form-action 'self'", "object-src 'none'"].join('; ');
const secure = (dir) => { for (const f of readdirSync(dir)) {
  const p = join(dir, f);
  if (statSync(p).isDirectory()) { secure(p); continue; }
  if (!f.endsWith('.html')) continue;
  const html = readFileSync(p, 'utf8');
  if (html.includes('http-equiv="Content-Security-Policy"')) continue;
  const hashes = [...new Set([...html.matchAll(/<script(?![^>]*\ssrc=)[^>]*>([\s\S]*?)<\/script>/g)].map((m) => `'sha256-${createHash('sha256').update(m[1]).digest('base64')}'`))].join(' ');
  if (!html.includes('<head>')) throw new Error(`No head in ${p}`);
  writeFileSync(p, html.replace('<head>', () => `<head><meta http-equiv="Content-Security-Policy" content="${policy(hashes)}"/>`));
} };
secure(root);
// What a page cannot say about itself goes into headers: .htaccess for Hostinger and other Apache servers, _headers for Netlify and Cloudflare Pages.
const HEADERS = { 'Content-Security-Policy': "frame-ancestors 'none'", 'X-Frame-Options': 'DENY', 'X-Content-Type-Options': 'nosniff', 'Referrer-Policy': 'same-origin', 'Strict-Transport-Security': 'max-age=31536000', 'Permissions-Policy': 'camera=(), microphone=(), geolocation=(), payment=()', 'X-Robots-Tag': 'noindex, nofollow' };
writeFileSync(join(root, '_headers'), `/*\n${Object.entries(HEADERS).map(([k, v]) => `  ${k}: ${v}`).join('\n')}\n`);
writeFileSync(join(root, '.htaccess'), `# Made by scripts/flatten.mjs
Options -Indexes -MultiViews
DirectoryIndex index.html
ErrorDocument 404 /404.html
<IfModule mod_rewrite.c>
  RewriteEngine On
  RewriteCond %{HTTPS} !=on
  RewriteCond %{HTTP:X-Forwarded-Proto} !=https
  RewriteRule ^ https://%{HTTP_HOST}%{REQUEST_URI} [R=301,L]
</IfModule>
<IfModule mod_headers.c>
${Object.entries(HEADERS).map(([k, v]) => `  Header always set ${k} "${v}"`).join('\n')}
  <FilesMatch "\\.(html|txt)$">
    Header set Cache-Control "no-cache"
  </FilesMatch>
</IfModule>
`);
console.log(`Exported site ready in ${root}${n ? ` (${n} prefetch files renamed)` : ''}`);
