"""Set up the TIFBOX backend on an empty Supabase project. No data comes from anywhere else.

    python setup.py check      look at the project, change nothing
    python setup.py install    create the tables, rules, functions and picture folders
    python setup.py update     add what is newer than the installed version. Changes rules and functions, no records
    python setup.py admin      make a sign-in for the admin panel (asks for the details)
    python setup.py selftest   try every role with temporary accounts, then remove them. Only before the first real kitchen
    python setup.py verify     compare the project with the installation files, change nothing

Reads secrets.env in this folder (see secrets.env.example) and the public key in tifbox_app/env.json.
"""
import base64, datetime, getpass, json, os, re, secrets, subprocess, sys, urllib.error, urllib.parse, urllib.request, uuid
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
FILES = sorted((ROOT / 'tifbox_app/supabase/migrations').glob('2026*.sql'))
BIN = os.environ.get('PG_BIN', r'C:\Program Files\PostgreSQL\17\bin')
tool = lambda n: str(Path(BIN) / (n + ('.exe' if os.name == 'nt' else ''))) if Path(BIN).exists() else n


def stop(text): sys.exit('\nSTOPPED: ' + text)


def settings():
    f = Path(os.environ.get('TIFBOX_SECRETS', HERE / 'secrets.env'))
    if not f.exists(): stop(f'{f.name} is missing. Copy secrets.env.example to {f.name} and fill it in.')
    s = {}
    for line in f.read_text(encoding='utf-8-sig').splitlines():
        m = re.match(r'\s*([A-Z_]+)\s*=\s*(.*?)\s*$', line)
        if m and m[2]: s[m[1]] = m[2].strip('"\'')
    for k in ('NEW_PROJECT', 'NEW_DB_URL', 'NEW_SERVICE_ROLE_KEY'):
        if k not in s: stop(f'{k} is empty in {f.name}.')
    s['NEW_DB_URL'] = tidy_url(s['NEW_DB_URL'])
    # The apps must point at the project that is set up here.
    app = json.loads((ROOT / 'tifbox_app/env.json').read_text(encoding='utf-8-sig'))
    s['ANON'] = s.get('NEW_ANON_KEY') or app['SUPABASE_ANON_KEY']
    s['API'] = s.get('NEW_API_URL') or f"https://{s['NEW_PROJECT']}.supabase.co"
    if 'NEW_API_URL' not in s and s['NEW_PROJECT'] not in app['SUPABASE_URL']: stop('tifbox_app/env.json points at another project.')
    return s


def tidy_url(url):
    """Accepts a password as it was typed: still in the brackets of the example, or with characters an address cannot hold."""
    m = re.fullmatch(r'(postgres(?:ql)?://)([^:/@]+):(.*)@([^@/]+)(/.*)?', url)
    if not m: return url
    p = m[3]
    if p.startswith('[') and p.endswith(']'): p = p[1:-1]
    if re.fullmatch(r'your.?password', p, re.I): p = ''
    return f"{m[1]}{m[2]}:{urllib.parse.quote(urllib.parse.unquote(p), safe='')}@{m[4]}{m[5] or ''}"


def connection(s):
    u = urllib.parse.urlparse(s['NEW_DB_URL'])
    if u.scheme not in ('postgres', 'postgresql') or not u.hostname: stop('NEW_DB_URL is not a connection string. It starts with postgresql://')
    if u.port == 6543: stop('NEW_DB_URL is the transaction pooler (port 6543). Use the Session pooler, port 5432.')
    if not u.password: stop('NEW_DB_URL has no password in it. Replace [YOUR-PASSWORD].')
    local = u.hostname in ('127.0.0.1', 'localhost')
    if local != ('127.0.0.1' in s['API']): stop('The database and the API address are not the same project.')
    if not local and s['NEW_PROJECT'] not in f'{u.username}@{u.hostname}': stop('NEW_DB_URL does not belong to NEW_PROJECT.')
    env = {k: v for k, v in os.environ.items() if not k.startswith('PG')}
    return {**env, 'PGHOST': u.hostname, 'PGPORT': str(u.port or 5432), 'PGUSER': urllib.parse.unquote(u.username), 'PGPASSWORD': urllib.parse.unquote(u.password),
            'PGDATABASE': u.path.lstrip('/') or 'postgres', 'PGCLIENTENCODING': 'UTF8', 'PGCONNECT_TIMEOUT': '20', 'PGSSLMODE': 'prefer' if local else 'require'}


class Db:
    def __init__(self, env): self.env = env

    def _psql(self, args, text=None):
        r = subprocess.run([tool('psql'), '-X', '-q', '-v', 'ON_ERROR_STOP=1', *args], env=self.env, input=text, capture_output=True, text=True, encoding='utf8', errors='replace')
        if r.returncode: raise RuntimeError(r.stderr.strip()[-1500:])
        return r.stdout

    def ask(self, sql): return [x for x in self._psql(['-At', '-f', '-'], f"begin read only;\n{sql}\n;commit;").splitlines() if x]
    def one(self, sql): return (self.ask(sql) or [''])[0]
    def do(self, sql): return self._psql(['-At', '-1', '-f', '-'], sql)
    def file(self, path): return self._psql(['-1', '-f', str(path)])


def call(s, method, path, body=None, token=None, key=None, kind='application/json'):
    """One request to the project, as an app makes it. Returns the status and the answer."""
    h = {'apikey': key or s['ANON'], 'content-type': kind, 'prefer': 'return=representation'}
    if token: h['authorization'] = f'Bearer {token}'
    data = body if isinstance(body, bytes) else None if body is None else json.dumps(body).encode()
    try:
        with urllib.request.urlopen(urllib.request.Request(s['API'] + path, data, h, method=method), timeout=40) as r: code, raw = r.status, r.read()
    except urllib.error.HTTPError as e: code, raw = e.code, e.read()
    except OSError as e: return 0, {'message': f"Could not reach {s['API']}: {e}"}
    try: return code, json.loads(raw) if raw else None
    except ValueError: return code, raw


TABLES = "select count(*) from pg_tables where schemaname = 'public'"


def check(s, db):
    try: print('PostgreSQL', db.one('show server_version'))
    except RuntimeError as e: stop(f'Could not connect: {e}')
    n = int(db.one(TABLES))
    print(f"{n} tables, {db.one('select count(*) from auth.users')} accounts")
    code, a = call(s, 'GET', '/auth/v1/settings')
    if code != 200: print(f'  The public key in tifbox_app/env.json was refused ({code}).')
    else:
        on = a.get('external', {})
        print('  Sign-in by email (kitchens, riders, admins):', 'on' if on.get('email') else 'OFF, turn it on')
        print('  Sign-in by SMS code (customers):', f"on, provider {a.get('sms_provider') or 'not set'}" if on.get('phone') else 'OFF. Customers cannot sign in until an SMS provider is set up')
        print('  New accounts:', 'OFF, turn "Allow new users to sign up" on' if a.get('disable_signup') else 'allowed')
    return n


def install(s, db):
    if int(db.one(TABLES)): stop('This project already has tables. Nothing was changed.')
    for f in FILES:
        print('Installing', f.name)
        # All or nothing: a problem leaves the project as empty as before.
        try: db.file(f)
        except RuntimeError as e: stop(f'Nothing was installed. {e}')
    verify(s, db)


def version(db):
    """The newest installation file that is in the project."""
    return db.one('select public._tifbox_version()') if db.one("select to_regprocedure('public._tifbox_version()') is not null") == 't' else FILES[0].name[:14]


def update(s, db):
    if not int(db.one(TABLES)): stop('Install the backend first.')
    todo = [f for f in FILES if f.name[:14] > version(db)]
    if not todo: print('Nothing to do, this is the newest version.')
    counts = lambda: db.ask(' union all '.join(db.ask(COUNTS)))
    before = counts()
    for f in todo:
        print('Adding', f.name)
        # All or nothing here too.
        try: db.file(f)
        except RuntimeError as e: stop(f'{f.name} was not added, everything is as before. {e}')
    if counts() != before: print('  Some records were added or removed in the meantime, by people using the apps.')
    return verify(s, db)


def verify(s, db):
    want = '\n'.join(f.read_text(encoding='utf-8') for f in FILES); bad = []
    def same(what, sql, names):
        have = set(db.ask(sql)); gone, more = names - have, have - names
        print(f'  {what}: {len(have)}' + (f', MISSING {sorted(gone)}' if gone else '') + (f', not from this file {sorted(more)}' if more else ''))
        if gone: bad.append(what)
    print('Compared with', ', '.join(f.name for f in FILES))
    if version(db) != FILES[-1].name[:14]: bad.append('version'); print('  BAD the project is older than these files. Run: python setup.py update')
    same('Tables', "select tablename from pg_tables where schemaname = 'public'", set(re.findall(r'^CREATE TABLE public\.(\w+)', want, re.M)))
    same('Functions', "select distinct p.proname from pg_proc p where pronamespace = 'public'::regnamespace and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e')", set(re.findall(r'^CREATE (?:OR REPLACE )?FUNCTION public\.(\w+)', want, re.M | re.I)))
    same('Views', "select viewname from pg_views where schemaname = 'public'", set(re.findall(r'^create (?:or replace )?view public\.(\w+)', want, re.M | re.I)))
    same('Triggers', "select tgname from pg_trigger where not tgisinternal and tgrelid::regclass::text in (select format('%s', c.oid::regclass) from pg_class c where relnamespace = 'public'::regnamespace) or tgname = 'on_auth_user_created'", set(re.findall(r'^create trigger (\w+)', want, re.M | re.I)))
    same('Access rules', "select policyname from pg_policies where schemaname in ('public', 'storage')", {a or b for a, b in re.findall(r'create policy (?:"([^"]+)"|(\w+))', want, re.I)} - {a for a, _ in replaced(want)})
    same('Picture folders', 'select id || case when public then \' public\' else \' private\' end from storage.buckets', {'meal-images public', 'payment-proofs private'})
    def rule(text, ok):
        print(f"  {'ok ' if ok else 'BAD'} {text}")
        if not ok: bad.append(text)
    left = {f'{t}|{p}' for p, t in replaced(want)} & set(db.ask("select tablename || '|' || policyname from pg_policies where schemaname in ('public', 'storage')"))
    rule('rules that were replaced are gone', not left)
    rule('visitors have no rights on private tables', not db.ask(PRIVATE))
    rule('visitors can call only the functions made for them', set(db.ask(OPEN)) == {'get_vendor_id', 'is_admin', 'is_location_owner', 'prepare_phone_sign_in', 'submit_support_ticket'})
    rule('at least one admin is an owner', db.one("select count(*) from public.profiles where role = 'admin'") == '0' or db.one("select count(*) from public.profiles where role = 'admin' and super_admin") != '0')
    rule('every table has access rules switched on', not db.ask("select relname from pg_class where relnamespace = 'public'::regnamespace and relkind = 'r' and not relrowsecurity"))
    rule('unpaid UPI orders end by themselves', db.one("select to_regclass('cron.job') is not null") == 't' and db.one("select count(*) from cron.job where jobname = 'tifbox-end-unpaid' and active") == '1' or '127.0.0.1' in s['API'])
    rule('live updates are on', int(db.one("select count(*) from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public'")) >= 7)
    code, _ = call(s, 'GET', '/rest/v1/plans?select=name'); rule('the public key works', code == 200)
    # What a stranger with the public key gets.
    for t in ('profiles', 'orders', 'addresses', 'payments', 'meals_ledger', 'subscriptions', 'support_tickets', 'notifications', 'audit_logs', 'wallet_transactions', 'cash_collections', 'vendor_payouts'):
        code, r = call(s, 'GET', f'/rest/v1/{t}?select=*&limit=1')
        if code == 200 and r: rule(f'strangers cannot read {t}', False)
    rule('strangers read nothing private', True) if not any('strangers' in b for b in bad) else None
    print('\nEverything is in place.' if not bad else f'\n{len(bad)} problems.')
    return not bad


def replaced(sql):
    """Rules that a later file removes and does not make again under the same name."""
    return [m.groups() for m in re.finditer(r'^drop policy (?:if exists )?"([^"]+)" on (?:public|storage)\.(\w+)', sql, re.M | re.I) if f'create policy "{m[1]}"' not in sql[m.end():]]

PRIVATE = """select c.relname from pg_class c where relnamespace = 'public'::regnamespace and relkind in ('r', 'v') and has_any_column_privilege('anon', c.oid, 'select, insert, update')
  and relname not in ('plans', 'plan_prices', 'zones', 'zone_areas', 'system_settings', 'meal_category_settings', 'vendors', 'vendor_locations', 'vendor_meals', 'vendor_slots', 'vendor_images', 'vendor_plans')"""
OPEN = "select distinct p.proname from pg_proc p where pronamespace = 'public'::regnamespace and has_function_privilege('anon', p.oid, 'execute') and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e')"


def add_admin(s, db, email, password, name, phone):
    code, r = call(s, 'POST', '/auth/v1/admin/users', {'email': email, 'password': password, 'email_confirm': True, 'app_metadata': {'role': 'admin'}, 'user_metadata': {'full_name': name, 'phone': phone}}, s['NEW_SERVICE_ROLE_KEY'], s['NEW_SERVICE_ROLE_KEY'])
    if code not in (200, 201): stop(f"The account was not made: {(r or {}).get('msg') if isinstance(r, dict) else code}")
    # Supabase stores the role a moment after the account, so the profile was made as a customer.
    i = str(uuid.UUID(r['id']))
    db.do(f"update public.profiles set role = 'admin', super_admin = true, phone = '{int(phone)}' where id = '{i}'")
    return i


def admin(s, db):
    if not int(db.one(TABLES)): stop('Install the backend first.')
    email = input('Email: ').strip().lower(); name = input('Full name: ').strip(); phone = re.sub(r'\D', '', input('Mobile number (10 digits): '))[-10:]
    if not re.fullmatch(r'[^\s@]+@[^\s@]+\.[^\s@]+', email) or len(name) < 2 or len(phone) != 10: stop('Please enter a valid email, name and 10-digit number.')
    password = getpass.getpass('Password (at least 10 characters, not shown): ')
    if len(password) < 10: stop('Use at least 10 characters.')
    if getpass.getpass('The same password again: ') != password: stop('The two passwords differ.')
    i = add_admin(s, db, email, password, name, phone)
    if db.one(f"select role from public.profiles where id = '{i}'") != 'admin': stop('The account was made, but is not an admin.')
    print('Done. Sign in to the admin panel with this email and password.')


COUNTS = "select format('select %L, count(*) from %s', c.oid::regclass, c.oid::regclass) from pg_class c where relkind = 'r' and (relnamespace = 'public'::regnamespace or c.oid in ('auth.users'::regclass, 'auth.identities'::regclass, 'storage.objects'::regclass)) order by 1"
PNG = base64.b64decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==')


def selftest(s, db):
    """Every step goes through the public API with the public key and the sign-in of that role, as in the apps."""
    if not int(db.one(TABLES)): stop('Install the backend first.')
    # Left over when an earlier test was cut off.
    db.do(CLEAN.replace('$MAIL', 'selftest-%@tifbox.invalid').replace('$TAG', '%'))
    if db.one("select (select count(*) from public.vendors) + (select count(*) from public.orders) + (select count(*) from public.profiles where role <> 'admin')") != '0':
        stop('This project is in use already. The test only runs before the first kitchen, customer and order.')
    counts = lambda: dict(x.split('|') for x in db.ask(' union all '.join(db.ask(COUNTS))))
    before = counts(); tag = secrets.token_hex(4); mail = lambda who: f'selftest-{who}-{tag}@tifbox.invalid'
    pw = secrets.token_urlsafe(18); good, bad, files = [], [], []
    def ok(text, yes, more=''):
        (good if yes else bad).append(text); print(f"  {'ok ' if yes else 'BAD'} {text}" + ('' if yes else f'  {str(more)[:300]}'))
        return yes
    def need(text, r):
        """A step the next ones depend on."""
        if not ok(text, r[0] < 300, r): raise RuntimeError(text)
        return r[1]
    def login(who):
        r = need(f'{who} signs in', call(s, 'POST', '/auth/v1/token?grant_type=password', {'email': mail(who), 'password': pw}))
        return r['access_token'], r['user']['id']
    rpc = lambda t, name, **a: call(s, 'POST', f'/rest/v1/rpc/{name}', a, t)
    get = lambda t, q: call(s, 'GET', f'/rest/v1/{q}', None, t)[1]
    no = lambda text, r: ok(text, r[0] >= 400, r)
    india = datetime.datetime.now(datetime.timezone.utc) + datetime.timedelta(hours=5, minutes=30); start = str(india.date() + datetime.timedelta(days=2)); digit = lambda n: f'60000000{n:02d}'
    try:
        add_admin(s, db, mail('admin'), pw, 'Self Test', digit(0)); boss, _ = login('admin')
        ok('the admin has the admin role', rpc(boss, '_tifbox_staff_ok')[1] is True)
        def kitchen(n, lat):
            v = need(f'the admin adds kitchen {n}', rpc(boss, 'admin_create_vendor', v_name=f'Self Test {n}', v_contact_name='Self Test', v_phone=digit(n), v_email=mail(f'kitchen{n}'), v_password=pw,
                v_details={'is_approved': True, 'is_veg': True, 'active_slots': ['Lunch', 'Dinner'], 'slug': f'selftest-{tag}-{n}'}, v_location_data={'name': 'Main', 'address_line1': '1 Test Road', 'city': 'Jaipur', 'pincode': '302017', 'geo_lat': lat, 'geo_lng': 75.80, 'serviceable_radius': 5000}))
            need(f'  with a meal', call(s, 'POST', '/rest/v1/vendor_meals', {'vendor_id': v, 'meal_type': 'STUDENT', 'title': 'Test Thali', 'price': 80, 'active': True, 'is_veg': True}, boss))
            need(f'  and its serving times', call(s, 'POST', '/rest/v1/vendor_slots', [{'vendor_id': v, 'slot_name': 'Lunch', 'start_time': '12:30', 'end_time': '13:30', 'active': True}, {'vendor_id': v, 'slot_name': 'Dinner', 'start_time': '19:30', 'end_time': '20:30', 'active': True}], boss))
            return v
        k1, k2 = kitchen(1, 26.85), kitchen(2, 26.851)
        rider = need('the admin adds a rider', rpc(boss, 'admin_create_user', new_email=mail('rider'), new_password=pw, new_name='Test Rider', new_role='delivery'))
        for who, n in (('customer', 5), ('stranger', 6)):
            i = need(f'an account for the {who}', rpc(boss, 'admin_create_user', new_email=mail(who), new_password=pw, new_name='Test Person', new_role='customer'))
            need('  with a phone number', rpc(boss, 'admin_set_sign_in_phone', p_user_id=i, p_phone=digit(n)))
        (a, _), (b, _), (r, _), (c, me), (x, other) = (login(w) for w in ('kitchen1', 'kitchen2', 'rider', 'customer', 'stranger'))

        print('Customer')
        home = need('the customer saves an address', call(s, 'POST', '/rest/v1/addresses', {'user_id': me, 'type': 'Home', 'details': '2 Test Road', 'city': 'Jaipur', 'pincode': '302017', 'latitude': 26.852, 'longitude': 75.801, 'is_default': True}, c))[0]['id']
        ok('the customer finds both kitchens', {v['id'] for v in get(c, 'vendors?select=id')} == {k1, k2})
        need('the kitchen sets its UPI ID', rpc(a, 'kitchen_save_upi', p_upi_id='selftest@upi', p_upi_name='Self Test'))
        q = {(p['plan_type'], p['meals_per_day']): p for p in need('the customer sees the plans', rpc(c, 'customer_plan_quotes', p_vendor_id=k1, p_meal_type='STUDENT', p_lat=26.852, p_lng=75.801))}
        ok('trial, weekly and monthly plans are offered', set(q) == {('trial', 1), ('weekly', 1), ('weekly', 2), ('monthly', 1), ('monthly', 2)}, list(q))
        def order(kind, by, day=start, **more):
            p, i = q[kind], str(uuid.uuid4())
            slots = ['lunch', 'dinner'] if kind[1] == 2 else ['lunch']
            return i, rpc(c, 'customer_place_order', p_request_id=i, p_vendor_id=k1, p_plan_id=p['plan_id'], p_meal_type='STUDENT', p_slots=slots, p_start_date=day, p_address_id=home, p_plan_price=p['price'], p_expected_total=p['price'], p_pay_by=by, **more)
        no('an order for yesterday is refused', order(('trial', 1), 'cod', str(india.date() - datetime.timedelta(days=1)))[1])
        cash, z = order(('weekly', 1), 'cod'); need('a weekly plan with cash is ordered', z)
        upi, z = order(('monthly', 2), 'upi'); need('a monthly two-meal plan with UPI is ordered', z)
        ok('7 and 60 meals are planned', (len(get(c, f'meals_ledger?select=id&order_id=eq.{cash}')), len(get(c, f'meals_ledger?select=id&order_id=eq.{upi}'))) == (7, 60))

        print('UPI payment')
        accept = lambda o: rpc(a, 'panel_set_meal_status', p_meal_id=get(a, f'meals_ledger?select=id&order_id=eq.{o}&order=delivery_date&limit=1')[0]['id'], p_status='ACCEPTED')
        no('the kitchen cannot accept before the payment', accept(upi))
        path = f'{me}/{upi}/{uuid.uuid4()}.png'; files.append(path)
        send = lambda t, p: call(s, 'POST', f'/storage/v1/object/payment-proofs/{p}', PNG, t, kind='image/png')
        no('someone else cannot upload into this order', send(x, path)); need('the customer uploads the screenshot', send(c, path))
        see = lambda t: call(s, 'GET', f'/storage/v1/object/authenticated/payment-proofs/{path}', None, t)
        need('the customer sends the payment number', rpc(c, 'customer_submit_payment', p_order_id=upi, p_reference='600000000001', p_proof_path=path))
        ok('the kitchen opens the screenshot', see(a)[0] == 200); no('another kitchen cannot', see(b)); no('another customer cannot', see(x)); no('a visitor cannot', see(None))
        pay = get(a, f'payments?select=id&order_id=eq.{upi}')[0]['id']
        no('another kitchen cannot confirm it', rpc(b, 'kitchen_review_payment', p_payment_id=pay, p_received=True)); no('the customer cannot confirm it', rpc(c, 'kitchen_review_payment', p_payment_id=pay, p_received=True))
        need('the kitchen confirms the payment', rpc(a, 'kitchen_review_payment', p_payment_id=pay, p_received=True))
        ok('the order is paid', get(c, f'orders?select=payment_status&id=eq.{upi}')[0]['payment_status'] == 'PAID')

        print('Kitchen, rider and holds')
        for o in (cash, upi): need('the kitchen accepts the order', accept(o))
        ok('the order is accepted for the customer', get(c, f'orders?select=status&id=eq.{cash}')[0]['status'].upper() == 'ACCEPTED', get(c, f'orders?select=status&id=eq.{cash}'))
        need('the kitchen gives the order to the rider', rpc(a, 'vendor_assign_delivery_partner', p_order_id=cash, p_delivery_partner_id=rider))
        hold = lambda act: rpc(c, 'bulk_toggle_meal_hold_idempotent', p_user_id=me, p_delivery_date=start, p_slots=['lunch'], p_action_type=act, p_action_id=str(uuid.uuid4()), p_actor_id=me)
        need('the customer holds a day', hold('HOLD')); ok('the day is on hold', 'HELD' in {m['status'].upper() for m in get(c, f'meals_ledger?select=status&delivery_date=eq.{start}')}); need('and takes it back', hold('RESUME'))
        ok('the order stays accepted', get(c, f'orders?select=status&id=eq.{cash}')[0]['status'].upper() == 'ACCEPTED')
        stopped = str(uuid.uuid4()); far = str(india.date() + datetime.timedelta(days=5))
        end = get(c, f'subscriptions?select=expiry_date&order_id=eq.{cash}')[0]['expiry_date']
        need('the kitchen closes for a day', rpc(a, 'kitchen_place_hold', p_id=stopped, p_start=far, p_end=far, p_slots=['lunch', 'dinner'], p_subscriptions=None, p_reason='Self test'))
        ok('the plan gets longer and keeps its 7 meals', get(c, f'subscriptions?select=expiry_date&order_id=eq.{cash}')[0]['expiry_date'] > end and len(get(c, f'meals_ledger?select=id&order_id=eq.{cash}&delivery_date=neq.{far}')) == 7)
        # Riders deliver on the day itself, so one meal is brought forward.
        meal = db.do(f"update public.meals_ledger set delivery_date = '{india.date()}' where id = (select id from public.meals_ledger where order_id = '{cash}' order by delivery_date limit 1) returning id").strip().splitlines()[0]
        for t, name, st in ((a, 'kitchen: cooking', 'PREPARING'), (a, 'kitchen: ready', 'READY_FOR_DISPATCH'), (r, 'rider: on the way', 'OUT_FOR_DELIVERY')): need(name, rpc(t, 'panel_set_meal_status', p_meal_id=meal, p_status=st))
        no('another kitchen cannot change this meal', rpc(b, 'panel_set_meal_status', p_meal_id=meal, p_status='DELIVERED'))
        ok('the order is not paid before the cash is recorded', get(c, f'orders?select=payment_status&id=eq.{cash}')[0]['payment_status'] == 'PENDING')
        need('the rider records the cash', rpc(r, 'submit_cash_collection', p_meal_id=meal, p_collected_amount=q[('weekly', 1)]['price'])); need('rider: delivered', rpc(r, 'panel_set_meal_status', p_meal_id=meal, p_status='DELIVERED'))
        ok('the order is paid now', get(c, f'orders?select=payment_status&id=eq.{cash}')[0]['payment_status'] == 'PAID')
        ok('the customer was told', len(get(c, 'notifications?select=id')) >= 3)
        need('the customer rates the meal', call(s, 'POST', '/rest/v1/meal_ratings', {'meal_id': meal, 'user_id': me, 'rating': 5, 'feedback': 'Test'}, c))

        print('Who sees what')
        ok('another kitchen sees none of these orders', not get(b, 'orders?select=id') and not get(b, 'meals_ledger?select=id') and not get(b, 'payments?select=id'))
        ok('another customer sees nothing', not any(get(x, f'{t}?select=id') for t in ('orders', 'meals_ledger', 'payments', 'addresses', 'subscriptions', 'notifications')))
        ok('the rider sees only the deliveries they have', {m['order_id'] for m in get(r, 'meals_ledger?select=order_id')} == {cash})
        for t, who in ((c, 'a customer'), (a, 'a kitchen'), (r, 'a rider')):
            no(f'{who} cannot use an admin function', rpc(t, 'admin_adjust_wallet', p_user_id=me, p_amount=500, p_type='credit', p_reason='Test'))
        call(s, 'PATCH', f'/rest/v1/profiles?id=eq.{me}', {'role': 'admin', 'wallet_balance': 9999}, c); call(s, 'PATCH', f'/rest/v1/orders?id=eq.{upi}', {'amount': 1}, c)
        p = get(c, f'profiles?select=role,wallet_balance&id=eq.{me}')[0]; ok('a customer cannot make themselves an admin or add credit', p['role'] == 'customer' and not float(p['wallet_balance'] or 0), p)
        ok('nor change a price', float(get(c, f'orders?select=amount&id=eq.{upi}')[0]['amount']) == float(q[('monthly', 2)]['price']))
        ok('the admin sees the orders of everyone', {o['id'] for o in get(boss, 'orders?select=id')} == {cash, upi})

        print('Attacks')
        no('a customer cannot read what a kitchen is paid', call(s, 'GET', f'/rest/v1/orders?select=vendor_price&id=eq.{cash}', None, c))
        ok('a kitchen reads its own share only', len(get(a, 'order_shares?select=id')) == 2 and not get(b, 'order_shares?select=id'))
        ok('a kitchen reads names and numbers, not profiles', not get(a, f'profiles?select=id&id=eq.{me}') and get(a, f'people?select=full_name&id=eq.{me}') == [{'full_name': 'Test Person'}])
        no('a visitor cannot read people', call(s, 'GET', '/rest/v1/people?select=id'))
        no('a kitchen cannot change its prices', call(s, 'PATCH', f'/rest/v1/vendor_meals?vendor_id=eq.{k1}', {'price': 1}, a))
        no('a kitchen cannot approve itself', call(s, 'PATCH', f'/rest/v1/vendors?id=eq.{k1}', {'rating': 5}, a))
        no('a rider cannot rewrite a box record', call(s, 'POST', '/rest/v1/tiffin_handovers', {'vendor_id': k1, 'delivery_partner_id': rider, 'date': start, 'slot': 'lunch', 'received_count': 1}, r))
        no('nobody writes orders directly, not even an admin', call(s, 'PATCH', f'/rest/v1/orders?id=eq.{cash}', {'amount': 1}, boss))
        plain = need('the admin adds an ordinary admin', rpc(boss, 'admin_create_user', new_email=mail('second'), new_password=pw, new_name='Second Admin', new_role='admin'))
        second, _ = login('second'); chief = get(boss, 'profiles?select=id&super_admin=eq.true&limit=1')[0]['id']
        no('who cannot change an owner', rpc(second, 'admin_reset_password', target_user_id=chief, new_password='Another-pass-1'))
        no('nor become one', call(s, 'PATCH', f'/rest/v1/profiles?id=eq.{plain}', {'super_admin': True}, second))
        need('the admin blocks the other customer', rpc(boss, 'admin_block_user', target_user_id=other, reason='Self test'))
        no('who is out at once', call(s, 'POST', '/rest/v1/addresses', {'user_id': other, 'type': 'Home', 'details': '2 Test Road', 'city': 'Jaipur', 'pincode': '302017', 'latitude': 26.852, 'longitude': 75.801}, x))
        need('the admin records a refund', rpc(boss, 'admin_record_refund', p_order_id=cash, p_amount=10, p_method='upi', p_note='Self test'))
        need('the website form reaches Support', call(s, 'POST', '/rest/v1/rpc/submit_support_ticket', {'p_name': 'Self Test', 'p_contact': mail('web'), 'p_topic': 'general', 'p_message': 'This is a self test.', 'p_source': 'website', 'p_website': ''}))
    except (RuntimeError, KeyError, IndexError, TypeError) as e: bad.append(str(e)); print('  Stopped here:', repr(e)[:300])
    finally:
        print('Removing the test data')
        if files: call(s, 'DELETE', '/storage/v1/object/payment-proofs', {'prefixes': files}, s['NEW_SERVICE_ROLE_KEY'], s['NEW_SERVICE_ROLE_KEY'])
        db.do(CLEAN.replace('$MAIL', f'selftest-%-{tag}@tifbox.invalid').replace('$TAG', tag))
        after = counts(); left = {t: f'{before[t]} -> {n}' for t, n in after.items() if n != before[t]}
        ok('nothing is left behind', not left, left)
    print(f'\n{len(good)} checks passed, {len(bad)} failed.')
    return not bad


# Only rows that belong to the accounts of this one test run.
CLEAN = """
create temp table who on commit drop as select id from auth.users where email like '$MAIL';
create temp table kit on commit drop as select id from public.vendors where profile_id in (select id from who);
create temp table ord on commit drop as select id from public.orders where user_id in (select id from who);
do $$ declare t record; n int := 1; k int; pass int := 0; begin
  -- Children first: repeat until nothing more can be deleted.
  while n > 0 and pass < 12 loop n := 0; pass := pass + 1;
    for t in select c.conrelid::regclass as tab, a.attname as col, case c.confrelid when 'public.vendors'::regclass then 'kit' when 'public.orders'::regclass then 'ord' else 'who' end as src
      from pg_constraint c join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
      where c.contype = 'f' and c.connamespace = 'public'::regnamespace and c.confrelid in ('auth.users'::regclass, 'public.profiles'::regclass, 'public.vendors'::regclass, 'public.orders'::regclass)
        and c.conrelid not in ('public.profiles'::regclass, 'public.system_settings'::regclass) loop
      begin execute format('delete from %s where %I in (select id from pg_temp.%s)', t.tab, t.col, t.src); get diagnostics k = row_count; n := n + k;
      exception when foreign_key_violation then n := n + 1; end;
    end loop;
  end loop;
end $$;
delete from public.support_tickets where contact like '%-$TAG@tifbox.invalid';
delete from auth.users where id in (select id from who);
delete from public.audit_logs where entity_id in (select id from kit union all select id from ord union all select id from who);
"""


if __name__ == '__main__':
    COMMANDS = {'check': check, 'install': install, 'update': update, 'admin': admin, 'selftest': selftest, 'verify': verify}
    if len(sys.argv) != 2 or sys.argv[1] not in COMMANDS: sys.exit(__doc__)
    s = settings(); print('Project', s['NEW_PROJECT'] if '127.0.0.1' not in s['API'] else 'on this computer')
    if COMMANDS[sys.argv[1]](s, Db(connection(s))) is False: sys.exit(1)
