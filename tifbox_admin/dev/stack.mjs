// DEVELOPMENT ONLY. A local stand-in for Supabase on http://127.0.0.1:54321:
// real PostgreSQL + the real PostgREST API server + a small sign-in endpoint.
import { spawn } from 'node:child_process';
import crypto from 'node:crypto';
import http from 'node:http';

const DB = process.env.DEV_DB ?? 'postgres://authenticator@127.0.0.1:55432/tdev';
if (!/@(127\.0\.0\.1|localhost)[:/]/.test(DB)) throw new Error('Local database only');
const SECRET = 'local-development-secret-only-0123456789';
const b64 = (x) => Buffer.from(typeof x === 'string' ? x : JSON.stringify(x)).toString('base64url');
export const jwt = (claims) => { const h = `${b64({ alg: 'HS256', typ: 'JWT' })}.${b64({ exp: Math.floor(Date.now() / 1000) + 36000, ...claims })}`; return `${h}.${crypto.createHmac('sha256', SECRET).update(h).digest('base64url')}`; };
const env = { ...process.env, PGRST_DB_URI: DB, PGRST_DB_SCHEMAS: 'public,dev', PGRST_DB_EXTRA_SEARCH_PATH: 'public,extensions', PGRST_DB_ANON_ROLE: 'anon', PGRST_JWT_SECRET: SECRET, PGRST_SERVER_HOST: '127.0.0.1', PGRST_SERVER_PORT: '54322', PGRST_DB_MAX_ROWS: '1000', PGRST_DB_CONFIG: 'false' };
// PostgREST for Windows sometimes stops by itself (exit code 3), so it is started again and requests wait until it is ready.
let api, ready, stopping = false, restarts = 0;
const start = () => {
  api = spawn(process.env.POSTGREST ?? 'F:/tfx/postgrest/v14/postgrest.exe', [], { env, stdio: ['ignore', 'inherit', 'pipe'] });
  ready = new Promise((r) => { let log = ''; api.stderr.on('data', (d) => { const t = String(d); if (/error|fatal/i.test(t)) process.stderr.write(t); log = (log + t).slice(-4000); if (log.includes('Schema cache loaded in')) r(); }); api.on('exit', (code) => { if (stopping) return; if (++restarts > 20) { console.log('PostgREST keeps stopping', code); process.exit(1); } start(); ready.then(r); }); });
};
start();
const cors = { 'access-control-allow-origin': '*', 'access-control-allow-headers': '*', 'access-control-allow-methods': '*', 'access-control-expose-headers': '*' };
const users = new Map();
const uploads = new Map();
const body = (req) => new Promise((r) => { const c = []; req.on('data', (d) => c.push(d)); req.on('end', () => r(Buffer.concat(c))); });
const session = (user, method = 'password') => { const access_token = jwt({ sub: user.id, role: 'authenticated', email: user.email, session_id: crypto.randomUUID(), amr: [{ method, timestamp: Math.floor(Date.now() / 1000) }] }); const refresh_token = crypto.randomUUID(); users.set(refresh_token, user); return { access_token, refresh_token, token_type: 'bearer', expires_in: 36000, expires_at: Math.floor(Date.now() / 1000) + 36000, user }; };
const json = (res, code, x) => { res.writeHead(code, { ...cors, 'content-type': 'application/json' }); res.end(JSON.stringify(x)); };
const dev = async (name, args) => (await fetch(`http://127.0.0.1:54322/rpc/${name}`, { method: 'POST', headers: { 'content-type': 'application/json', 'content-profile': 'dev', authorization: `Bearer ${jwt({ role: 'service_role' })}` }, body: JSON.stringify(args) }).then((r) => (r.status === 204 ? null : r.json())));
// No SMS leaves this computer: the last code of a number is at /dev/code?phone=91…, and printed here.
const codes = new Map();
const OTP_WAIT = Number(process.env.OTP_WAIT ?? 60);
const stop = () => { stopping = true; api.kill(); process.exit(); };
process.on('message', stop); process.on('SIGINT', stop); process.on('SIGTERM', stop);
await ready;
http.createServer(async (req, res) => {
  if (req.method === 'OPTIONS') { res.writeHead(204, cors); return res.end(); }
  const u = new URL(req.url, 'http://x');
  const data = await body(req);
  if (u.pathname === '/auth/v1/token') {
    await ready;
    const p = JSON.parse(data);
    if (u.searchParams.get('grant_type') === 'refresh_token') return users.has(p.refresh_token) ? json(res, 200, session(users.get(p.refresh_token))) : json(res, 400, { error_code: 'refresh_token_not_found', msg: 'Invalid refresh token' });
    const r = await fetch('http://127.0.0.1:54322/rpc/login', { method: 'POST', headers: { 'content-type': 'application/json', 'content-profile': 'dev', authorization: `Bearer ${jwt({ role: 'service_role' })}` }, body: JSON.stringify({ p_email: p.email ?? '', p_password: p.password ?? '' }) });
    const user = await r.json();
    return user?.id ? json(res, 200, session(user)) : json(res, 400, { error_code: 'invalid_credentials', msg: 'Invalid login credentials' });
  }
  if (u.pathname === '/auth/v1/otp') {
    await ready;
    const p = JSON.parse(data), phone = String(p.phone ?? '').replace(/\D/g, ''), code = String(crypto.randomInt(100000, 1000000));
    const r = await dev('send_code', { p_phone: phone, p_create: p.create_user !== false, p_wait: OTP_WAIT, p_code: code });
    if (r === 'ok') { codes.set(phone, code); console.log(`Code for ${phone}: ${code}`); return json(res, 200, {}); }
    return json(res, r === 'over_sms_send_rate_limit' ? 429 : r === 'unexpected_failure' ? 500 : 422, { error_code: r, msg: { otp_disabled: 'Signups not allowed for otp', over_sms_send_rate_limit: 'For security purposes, you can only request this after 60 seconds.', unexpected_failure: 'Database error saving new user' }[r] ?? 'Invalid phone number format' });
  }
  if (u.pathname === '/auth/v1/verify') {
    await ready;
    const p = JSON.parse(data), user = await dev('check_code', { p_phone: p.phone ?? '', p_code: p.token ?? '' });
    return user?.id ? json(res, 200, session(user, 'otp')) : json(res, 403, { error_code: 'otp_expired', msg: 'Token has expired or is invalid' });
  }
  if (u.pathname === '/auth/v1/admin/users') { const p = JSON.parse(data), r = await dev('add_user', { p_email: p.email, p_password: p.password, p_app: p.app_metadata, p_user: p.user_metadata }); return typeof r === 'string' ? json(res, 200, { id: r }) : json(res, 422, { msg: r.message }); }
  if (u.pathname === '/dev/code') return json(res, 200, { code: codes.get(u.searchParams.get('phone')) ?? null });
  if (u.pathname === '/auth/v1/user') { const c = JSON.parse(Buffer.from((req.headers.authorization ?? '').split('.')[1] ?? 'e30', 'base64url')); return json(res, c.sub ? 200 : 401, { id: c.sub, email: c.email, aud: 'authenticated', role: 'authenticated', app_metadata: {}, user_metadata: {} }); }
  if (u.pathname === '/auth/v1/logout') return json(res, 204, {});
  if (u.pathname.startsWith('/storage/v1/object/public/')) { const f = uploads.get(u.pathname.slice(26)); if (!f) return json(res, 404, {}); res.writeHead(200, { ...cors, 'content-type': f.type }); return res.end(f.data); }
  // Private files follow the same access rules as in Supabase: storage.objects decides.
  if (req.method === 'DELETE' && u.pathname.startsWith('/storage/v1/object/')) { const { prefixes } = JSON.parse(data), bucket = u.pathname.slice(19); await dev('remove_objects', { p_bucket: bucket, p_names: prefixes }); prefixes.forEach((n) => uploads.delete(`${bucket}/${n}`)); return json(res, 200, []); }
  if (u.pathname.startsWith('/storage/v1/object/')) {
    const key = decodeURIComponent(u.pathname.slice(19).replace(/^authenticated\//, '')), [bucket, ...rest] = key.split('/');
    const ask = (name) => fetch(`http://127.0.0.1:54322/rpc/${name}`, { method: 'POST', headers: { 'content-type': 'application/json', 'content-profile': 'dev', ...(req.headers.authorization ? { authorization: req.headers.authorization } : {}) }, body: JSON.stringify({ p_bucket: bucket, p_name: rest.join('/') }) });
    await ready;
    if (req.method === 'GET') { const f = uploads.get(key), can = f && (await ask('can_read').then((r) => r.json())) === true; if (!can) return json(res, 400, { statusCode: '404', error: 'not_found', message: 'Object not found' }); res.writeHead(200, { ...cors, 'content-type': f.type }); return res.end(f.data); }
    const r = await ask('put_object'); if (!r.ok) return json(res, 400, { statusCode: '403', error: 'Unauthorized', message: 'new row violates row-level security policy' });
    let file = { type: req.headers['content-type'], data };
    if (/^multipart/.test(file.type ?? '')) { const cut = Buffer.from('\r\n\r\n'), mark = Buffer.from(`\r\n--${/boundary="?([^";]+)/.exec(file.type)[1]}`); for (let i = 0; i >= 0 && i < data.length;) { const h = data.indexOf(cut, i); if (h < 0) break; const head = data.subarray(i, h).toString(), end = data.indexOf(mark, h + 4); if (/filename=/.test(head)) { file = { type: /content-type: *([^\r\n]+)/i.exec(head)?.[1] ?? 'image/jpeg', data: data.subarray(h + 4, end) }; break; } i = end + 2; } }
    uploads.set(key, file); return json(res, 200, { Key: key, Id: key });
  }
  if (!u.pathname.startsWith('/rest/v1')) return json(res, 404, {});
  const headers = { ...req.headers }; delete headers.host; delete headers.apikey; delete headers.connection;
  if (headers.authorization === `Bearer ${req.headers.apikey}`) delete headers.authorization;
  await ready;
  const q = http.request({ host: '127.0.0.1', port: 54322, path: req.url.slice(8) || '/', method: req.method, headers }, (r) => { const h = { ...r.headers, ...cors }; res.writeHead(r.statusCode, h); r.pipe(res); });
  q.on('error', (e) => json(res, 502, { message: e.message })); q.end(data);
}).listen(54321, '127.0.0.1', () => console.log('Local Supabase stand-in on http://127.0.0.1:54321'));
