// Runs a browser test with its own local API. Usage: node tests/run.mjs <database> <test file> [args]
import { spawn } from 'node:child_process';
const [db, file, ...args] = process.argv.slice(2);
const api = spawn(process.execPath, ['dev/stack.mjs'], { env: { ...process.env, DEV_DB: `postgres://authenticator@127.0.0.1:55432/${db}` }, stdio: ['ignore', 'inherit', 'inherit', 'ipc'] });
let up = false;
for (let i = 0; i < 40 && !up; i++) { await new Promise((r) => setTimeout(r, 500)); up = await fetch('http://127.0.0.1:54321/rest/v1/plans?select=id&limit=1').then((r) => r.ok || r.status === 401).catch(() => false); }
if (!up) { api.kill(); throw new Error('The local API did not start. Is PostgreSQL running on port 55432?'); }
const code = await new Promise((r) => spawn(process.execPath, [file, ...args], { stdio: 'inherit' }).on('exit', r));
api.send('stop'); await new Promise((r) => api.on('exit', r));
process.exit(code ?? 1);
