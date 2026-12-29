"""Back up the TIFBOX Supabase database and prove the backup restores.

    python backup/backup.py

Asks for the connection string (Supabase > Connect > Session pooler). It is not saved or shown.
Reads only: the export runs in a read-only transaction. The copy is restored into a throwaway
PostgreSQL on this computer, and every table is compared with the original, row by row.

The backup holds customer data. Keep the folder private and out of git.
"""
import argparse, datetime, getpass, hashlib, json, os, re, shutil, socket, subprocess, sys, tempfile, urllib.parse
from pathlib import Path

ap = argparse.ArgumentParser()
ap.add_argument('--out', default=r'F:\tifbox_backups')
ap.add_argument('--bin', default=r'C:\Program Files\PostgreSQL\17\bin', help='folder with pg_dump')
a = ap.parse_args()
EXE = '.exe' if os.name == 'nt' else ''
tool = lambda n: str(Path(a.bin) / (n + EXE))
SCHEMAS = ('public', 'auth', 'storage')

url = os.environ.get('TIFBOX_DB_URL') or getpass.getpass('Connection string (typing is hidden): ').strip()
u = urllib.parse.urlparse(url)
if u.scheme not in ('postgres', 'postgresql') or not u.hostname:
    sys.exit('That is not a connection string. It starts with postgresql://')
if u.port == 6543:
    sys.exit('This is the transaction pooler (port 6543). Use the Session pooler string, port 5432.')
live = {**os.environ, 'PGHOST': u.hostname, 'PGPORT': str(u.port or 5432), 'PGUSER': urllib.parse.unquote(u.username or 'postgres'),
        'PGPASSWORD': urllib.parse.unquote(u.password or ''), 'PGDATABASE': u.path.lstrip('/') or 'postgres', 'PGCLIENTENCODING': 'UTF8',
        'PGCONNECT_TIMEOUT': '20', 'PGSSLMODE': 'prefer' if u.hostname in ('127.0.0.1', 'localhost') else 'require'}
live.pop('TIFBOX_DB_URL', None)

SETUP = "set timezone='UTC'; set datestyle='ISO'; set intervalstyle='postgres'; set extra_float_digits=1; set bytea_output='hex'; set search_path=pg_catalog;"
inlist = ','.join(f"'{s}'" for s in SCHEMAS)
TABLES = f"select format('%I.%I', schemaname, tablename) from pg_tables where schemaname in ({inlist}) order by 1;"
SHAPE = f"""select json_build_object(
 'tables', (select count(*) from pg_tables where schemaname in ({inlist})),
 'columns', (select count(*) from information_schema.columns where table_schema in ({inlist})),
 'constraints', (select count(*) from pg_constraint c join pg_namespace n on n.oid=c.connamespace where n.nspname in ({inlist}) and c.contype in ('p','u','f','c')),
 'indexes', (select count(*) from pg_indexes where schemaname in ({inlist})),
 'functions', (select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname in ({inlist}) and not exists (select 1 from pg_depend d where d.objid=p.oid and d.deptype='e')),
 'triggers', (select count(*) from pg_trigger t join pg_class c on c.oid=t.tgrelid join pg_namespace n on n.oid=c.relnamespace where n.nspname in ({inlist}) and not t.tgisinternal),
 'policies', (select count(*) from pg_policies where schemaname in ({inlist})));"""


class Session:
    """One psql kept open, so its snapshot stays valid while pg_dump runs."""
    def __init__(self, env):
        self.p = subprocess.Popen([tool('psql'), '-X', '-qAt', '-v', 'ON_ERROR_STOP=1'], env=env, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, encoding='utf8')

    def ask(self, sql):
        self.p.stdin.write(sql + '\n\\echo __END__\n'); self.p.stdin.flush()
        out = []
        while True:
            line = self.p.stdout.readline()
            if not line:
                raise RuntimeError(self.p.stderr.read().strip() or 'psql stopped')
            if line.strip() == '__END__':
                return out
            out.append(line.rstrip('\r\n'))

    def prints(self, tables):
        """Row count and an order-free fingerprint of the full content of each table."""
        return {t: self.ask(f"select count(*) || ' ' || coalesce(sum(hashtextextended(t::text, 0)::numeric), 0) from only {t} t;")[0] for t in tables}

    def close(self):
        self.p.stdin.close(); self.p.wait()


def run(cmd, env, **k):
    return subprocess.run(cmd, env=env, capture_output=True, text=True, encoding='utf8', errors='replace', **k)


print('Connecting (read only)...')
s = Session(live)
try:
    s.ask(SETUP + 'begin isolation level repeatable read, read only;')
    version = int(s.ask('show server_version_num;')[0]) // 10000
    snap = s.ask('select pg_export_snapshot();')[0]
except RuntimeError as e:
    sys.exit(f'Could not connect: {e}')
ours = int(re.search(r'(\d+)', run([tool('pg_dump'), '--version'], live).stdout)[1])
if ours < version:
    sys.exit(f'The database is PostgreSQL {version}, but the tools here are {ours}. Install PostgreSQL {version} or newer.')

folder = Path(a.out) / datetime.datetime.now().strftime('%Y-%m-%d_%H%M%S')
folder.mkdir(parents=True)
dump = folder / 'tifbox.dump'
print('Exporting...')
r = run([tool('pg_dump'), '-Fc', f'--snapshot={snap}', *[f'--schema={x}' for x in SCHEMAS], '-f', str(dump)], live)
if r.returncode:
    sys.exit(f'Export failed:\n{r.stderr}')
print('Reading every table for comparison...')
tables = s.ask(TABLES)
want = s.prints(tables)
shape = json.loads(''.join(s.ask(SHAPE)))
ext = [x.split('|') for x in s.ask("select extname, nspname from pg_extension e join pg_namespace n on n.oid = e.extnamespace where extname <> 'plpgsql' order by 1;")]
s.ask('rollback;'); s.close()
r = run([tool('pg_restore'), '--schema-only', '--no-owner', '-f', str(folder / 'schema.sql'), str(dump)], live)
if r.returncode:
    sys.exit(f'The backup file cannot be read:\n{r.stderr}')

print('Restoring into a throwaway database on this computer...')
tmp = Path(tempfile.mkdtemp(prefix='verify_', dir=folder))
with socket.socket() as k:
    k.bind(('127.0.0.1', 0)); port = k.getsockname()[1]
local = {**{k: v for k, v in os.environ.items() if not k.startswith('PG') and k != 'TIFBOX_DB_URL'}, 'PGHOST': '127.0.0.1', 'PGPORT': str(port), 'PGUSER': 'postgres', 'PGDATABASE': 'postgres', 'PGCLIENTENCODING': 'UTF8'}
started = False
try:
    r = run([tool('initdb'), '-D', str(tmp / 'd'), '-U', 'postgres', '-A', 'trust', '-E', 'UTF8', '--locale=C'], local)
    if r.returncode: sys.exit(r.stderr)
    # The server must not inherit our pipes, or this would wait for it to stop.
    started = subprocess.run([tool('pg_ctl'), '-D', str(tmp / 'd'), '-o', f'-p {port} -c listen_addresses=127.0.0.1 -c fsync=off', '-l', str(tmp / 'log'), '-w', 'start'], env=local, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode == 0
    if not started: sys.exit('Could not start the throwaway database: ' + (tmp / 'log').read_text(errors='replace'))
    prep = 'create role anon; create role authenticated; create role service_role bypassrls; create role authenticator; create role supabase_admin; create role supabase_auth_admin; create role supabase_storage_admin; create role dashboard_user;'
    run([tool('psql'), '-X', '-c', prep], local)
    absent = []
    for e, where in ext:  # Some are Supabase's own and are not available here.
        make = '' if where in ('pg_catalog', e) else f'create schema if not exists "{where}";'
        if run([tool('psql'), '-X', '-v', 'ON_ERROR_STOP=1', '-c', make + f'create extension if not exists "{e}" ' + ('cascade' if not make else f'with schema "{where}" cascade')], local).returncode: absent.append(e)
    # Database webhooks call a function that only Supabase has. An empty one lets their triggers be compared.
    run([tool('psql'), '-X', '-c', 'create schema supabase_functions; create function supabase_functions.http_request() returns trigger language plpgsql as $$ begin return new; end $$;'], local)
    r = run([tool('pg_restore'), '--no-owner', '--no-privileges', '-d', 'postgres', str(dump)], local)
    errors = [x for x in r.stderr.splitlines() if 'error:' in x and 'schema "public" already exists' not in x]
    v = Session(local); v.ask(SETUP)
    got_tables = v.ask(TABLES)
    got = v.prints([t for t in tables if t in got_tables])
    got_shape = json.loads(''.join(v.ask(SHAPE))); v.close()
finally:
    if started: subprocess.run([tool('pg_ctl'), '-D', str(tmp / 'd'), '-m', 'immediate', 'stop'], env=local, stdout=subprocess.DEVNULL)
    shutil.rmtree(tmp, ignore_errors=True)

bad = [t for t in tables if got.get(t) != want[t]]
diff = {k: (shape[k], got_shape[k]) for k in shape if shape[k] != got_shape[k]}
ok = not bad and not diff and not errors
sha = hashlib.sha256(dump.read_bytes()).hexdigest()
rows = sum(int(x.split()[0]) for x in want.values())
lines = ['# TIFBOX database backup', '', f'- Result: **{"VERIFIED" if ok else "NOT VERIFIED"}**', f'- Taken: {datetime.datetime.now():%d %b %Y %H:%M}', f'- PostgreSQL {version}, schemas: {", ".join(SCHEMAS)}',
         f'- File: tifbox.dump, {dump.stat().st_size:,} bytes', f'- SHA-256: {sha}', f'- {len(tables)} tables, {rows:,} rows', f'- Extensions: {", ".join(e for e, _ in ext)}', '',
         '| Structure | Live | Restored |', '|---|---|---|', *[f'| {k} | {shape[k]} | {got_shape[k]} |' for k in shape], '',
         '| Table | Rows | Restored copy |', '|---|---|---|', *[f'| {t} | {want[t].split()[0]} | {"same" if t not in bad else "DIFFERENT: " + (got.get(t, "missing").split()[0])} |' for t in tables]]
if absent: lines += ['', f'Extensions not available on this computer: {", ".join(absent)}']
if errors: lines += ['', '## Restore messages', '', '```', *errors, '```']
lines += ['', 'Not included: uploaded image files (only their list), Supabase dashboard settings, API keys, SMS settings and edge functions.']
(folder / 'fingerprints.json').write_text(json.dumps(want), encoding='utf8')
(folder / 'REPORT.md').write_text('\n'.join(lines) + '\n', encoding='utf8')
print(f'\n{"VERIFIED: the backup restores and every row matches." if ok else "NOT VERIFIED: see REPORT.md."}\n{len(tables)} tables, {rows:,} rows\n{folder}')
for x in ([f'different: {t}' for t in bad] + [f'{k}: live {x}, restored {y}' for k, (x, y) in diff.items()] + errors)[:15]: print(' ', x)
sys.exit(0 if ok else 1)
