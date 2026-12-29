// Uses the built panel the way an admin would, then checks the database and what the customer app would read.
// Needs the local stack (npm run dev:stack) and a freshly seeded database. Never point this at the live project.
import { execFileSync } from 'node:child_process';
import { API, BASE, ROOT, launch, serve, signIn } from './lib.mjs';

const PSQL = process.env.PSQL ?? 'C:/Program Files/PostgreSQL/17/bin/psql.exe';
const psql = (...a) => execFileSync(PSQL, ['-h', '127.0.0.1', '-p', '55432', '-U', 'postgres', '-d', 'tdev', '-qAt', '-v', 'ON_ERROR_STOP=1', ...a], { encoding: 'utf8', env: { ...process.env, PGCLIENTENCODING: 'UTF8' }, stdio: ['ignore', 'pipe', 'pipe'] }).trim();
const sql = (q) => psql('-c', q);
psql('-f', `${ROOT}dev/seed.sql`);
sql("notify pgrst, 'reload schema'");

let pass = 0; const failed = [];
const ok = (cond, name, more = '') => { if (cond) { pass++; } else { failed.push(name); console.log(`FAIL ${name} ${more}`); } };
const eq = (got, want, name) => ok(String(got) === String(want), name, `(got ${got}, wanted ${want})`);
const token = async (email) => (await (await fetch(`${API}/auth/v1/token?grant_type=password`, { method: 'POST', body: JSON.stringify({ email, password: 'Tifbox-dev-1' }) })).json()).access_token;
/** Signs in the way the customer and rider apps do: ask for a code, then send it back. */
const byCode = async (phone) => {
  sql(`delete from dev.codes where phone='91${phone}'`);
  const post = (path, body) => fetch(`${API}/auth/v1/${path}`, { method: 'POST', body: JSON.stringify(body) });
  if (!(await post('otp', { phone: `91${phone}` })).ok) return null;
  const { code } = await (await fetch(`${API}/dev/code?phone=91${phone}`)).json();
  return (await (await post('verify', { type: 'sms', phone: `91${phone}`, token: code })).json()).access_token;
};
const call = async (t, path, init = {}) => { const r = await fetch(`${API}/rest/v1/${path}`, { ...init, headers: { 'content-type': 'application/json', ...(t && { authorization: `Bearer ${t}` }), ...init.headers } }); const text = await r.text(); let body = text; try { body = JSON.parse(text); } catch { /* empty */ } return { status: r.status, body }; };
const fn = (t, name, args = {}) => call(t, `rpc/${name}`, { method: 'POST', body: JSON.stringify(args) });

const server = await serve(), browser = await launch();
const ctx = await browser.newContext({ viewport: { width: 1360, height: 900 }, acceptDownloads: true });
const page = await ctx.newPage();
const noise = [];
page.on('pageerror', (e) => noise.push(e.message));
page.on('console', (m) => { if (m.type() === 'error') noise.push(m.text()); });
page.setDefaultTimeout(8000);
const go = async (p) => { await page.goto(BASE + p); await page.locator('main h1').first().waitFor(); };
const dialog = () => page.locator('dialog[open]').last();
const btn = (name, exact = true) => page.getByRole('button', { name, exact });
const fill = async (values) => { for (const [label, v] of Object.entries(values)) { const f = dialog().getByLabel(label, { exact: false }).first(); const kind = await f.evaluate((e) => (e.tagName === 'SELECT' ? 'select' : e.type)); if (kind === 'select') await f.selectOption(v); else if (kind === 'checkbox') await f.setChecked(v); else await f.fill(v); } };
const save = async (name, toast) => { await dialog().getByRole('button', { name, exact: true }).click(); await page.locator('.toast', { hasText: toast }).first().waitFor(); };
const step = async (name, work) => { try { await work(); } catch (e) { failed.push(name); console.log(`FAIL ${name}: ${e.message.split('\n').slice(0, 4).join(' | ')}`); await page.screenshot({ path: `${ROOT}tests/out/fail-${failed.length}.png` }); for (let i = 0; i < 3 && await page.locator('dialog[open]').count(); i++) await page.keyboard.press('Escape'); } };
const A = (n) => `a0000000-0000-4000-8000-0000000000${n}`;
const orderOf = (n) => sql(`select id from orders where user_id='${A(30 + n)}' and coalesce(order_type::text,'NORMAL')='NORMAL' order by created_at limit 1`);
const lastAudit = (action) => sql(`select count(*) from audit_logs where action='${action}' and admin_id='${A('01')}'`);

// ---------- Who may enter
await step('sign in', async () => {
  await signIn(page, 'admin@dev.local', 'wrong-password');
  await page.getByText('The email or password is not correct.').waitFor(); pass++;
  for (const who of ['customer1', 'kitchen1', 'rider1']) { await signIn(page, `${who}@dev.local`); await page.getByText('This account is not an admin account.').waitFor(); ok(!(await page.locator('.shell').count()), `${who} cannot open the panel`); }
  await signIn(page); await page.getByRole('heading', { name: 'Hello, Meera' }).waitFor(); pass++;
  await page.reload(); await page.getByRole('heading', { name: 'Hello, Meera' }).waitFor(); pass++;
});

// ---------- Orders
const c4 = await token('customer4@dev.local');
await step('meal status', async () => {
  const o = orderOf(4);
  await go(`/orders/view/?id=${o}`);
  await page.locator('tr', { hasText: 'Cooking' }).getByRole('button', { name: 'Update' }).click();
  await fill({ 'New status': 'OUT_FOR_DELIVERY' });
  await save('Save', 'Saved. The app');
  eq(sql(`select count(*) from meals_ledger where order_id='${o}' and status='OUT_FOR_DELIVERY'`), 1, 'meal is on the way in the database');
  eq((await call(c4, `orders?select=status&id=eq.${o}`)).body[0].status, 'OUT_FOR_DELIVERY', 'the customer app sees the order on the way');
  ok((await call(c4, 'notifications?select=title&order=created_at.desc&limit=5')).body.length > 0, 'the customer has a notification');
  await page.locator('tr', { hasText: 'Not started' }).first().getByRole('button', { name: 'Update' }).click();
  await fill({ 'New status': 'CANCELLED' });
  await dialog().getByRole('button', { name: 'Save' }).click();
  await dialog().getByText('Enter reason.').waitFor(); pass++;
  await fill({ Reason: 'Customer is away' });
  await save('Save', 'Saved. The app');
  eq(sql(`select count(*) from meals_ledger where order_id='${o}' and upper(status::text)='CANCELLED'`), 1, 'only one meal was cancelled');
  await page.getByText('Customer is away').first().waitFor(); pass++;
});
await step('kitchen and rider', async () => {
  const o = orderOf(12);
  await go(`/orders/view/?id=${o}`);
  await btn('Change kitchen or rider').click();
  await dialog().getByLabel('Rider').locator('option', { hasText: 'Ramesh Kumar' }).waitFor({ state: 'attached' });
  await fill({ Rider: { label: 'Ramesh Kumar' }, Note: 'Nearest rider' });
  await save('Save', 'The kitchen and rider see it now');
  eq(sql(`select delivery_partner_id from orders where id='${o}'`), A(11), 'the rider is on the order');
  eq(sql(`select count(distinct delivery_partner_id) from meals_ledger where order_id='${o}' and delivery_partner_id='${A(11)}'`), 1, 'the rider is on its meals');
  const r = await token('rider1@dev.local');
  ok((await call(r, `meals_ledger?select=id&order_id=eq.${o}`)).body.length > 0, 'the rider can see the new meals');
});
await step('refund', async () => {
  const o = orderOf(4), before = Number(sql(`select coalesce(wallet_balance,0) from profiles where id='${A(34)}'`));
  await go(`/orders/view/?id=${o}`);
  await btn('Record refund').click();
  await fill({ Amount: '99999' });
  await fill({ Reason: 'Late delivery' });
  await dialog().getByRole('button', { name: 'Record refund' }).click();
  await dialog().getByText('This must be 609 or less.').waitFor(); pass++;
  await fill({ Amount: '87' });
  await save('Record refund', 'Refund recorded');
  eq((await call(c4, `profiles?select=wallet_balance&id=eq.${A(34)}`)).body[0].wallet_balance, before + 87, 'the customer app shows the refund in the wallet');
  await page.locator('.facts div', { hasText: 'Refunded' }).getByText('₹87').waitFor(); pass++;
});
await step('cancel order', async () => {
  const o = orderOf(13);
  await go(`/orders/view/?id=${o}`);
  await btn('Cancel order').click();
  await dialog().getByLabel('Reason').fill('Kitchen closed');
  await save('Cancel the order', 'Order cancelled');
  eq(sql(`select status from orders where id='${o}'`), 'cancelled', 'the order is cancelled');
  eq(sql(`select count(*) from meals_ledger where order_id='${o}' and upper(status::text)<>'CANCELLED'`), 0, 'its meals are cancelled');
  eq(lastAudit('ORDER_CANCELLED'), 1, 'the cancellation is in the log');
  await btn('Cancel order').waitFor({ state: 'detached' }); pass++;
});
await step('find, filter, sort, page, export', async () => {
  const o = orderOf(5);
  await go('/orders/');
  await page.getByLabel('Customer, phone or order number').fill('rohan');
  await page.waitForURL(/q=rohan/); await page.locator('.pager', { hasText: '1–1 of 1' }).waitFor(); pass++;
  await page.getByLabel('Customer, phone or order number').fill(`#${o.slice(0, 8)}`);
  await page.locator('tbody tr', { hasText: 'Rohan Mehta' }).waitFor(); eq(await page.locator('tbody tr').count(), 1, 'an order is found by its number');
  await page.getByLabel('Customer, phone or order number').fill('zzzz,)(%');
  await page.getByText('Nothing matches').waitFor(); pass++;
  await btn('Clear').click(); await page.locator('tbody tr').nth(3).waitFor();
  await page.getByRole('combobox', { name: 'Status' }).selectOption('ended'); await page.waitForURL(/status=ended/); await page.locator('.pager', { hasText: 'of 1' }).waitFor(); pass++;
  await page.reload(); await page.locator('.pager', { hasText: 'of 1' }).waitFor(); pass++;
  await btn('Clear').click(); await page.locator('tbody tr').nth(3).waitFor();
  await btn('Amount').click(); await page.waitForURL(/sort=amount/); await page.locator('.table-wrap:not(.stale)').waitFor(); await page.waitForTimeout(600);
  const amounts = (await page.locator('tbody td:last-child').allTextContents()).map((x) => Number(x.replace(/[^\d.]/g, '')));
  ok(amounts.every((x, i) => !i || amounts[i - 1] >= x), 'orders sort by amount', amounts.join());
  const [file] = await Promise.all([page.waitForEvent('download'), btn('Export').click()]);
  const text = await (await file.createReadStream()).toArray().then((c) => Buffer.concat(c).toString('utf8'));
  eq(text.trim().split('\r\n').length - 1, sql('select count(*) from orders'), 'the export has every order');
  ok(text.includes('Aarav Sharma') && text.startsWith('\uFEFFOrder,'), 'the export has names and headings');
  await page.keyboard.press('/'); await page.keyboard.type('annapurna'); await page.locator('.find-list a', { hasText: 'Annapurna Rasoi' }).first().click(); await page.getByRole('heading', { level: 1, name: 'Annapurna Rasoi' }).waitFor(); pass++;
});
await step('deliveries', async () => {
  await go('/deliveries/');
  const n = sql("select count(*) from meals_ledger where delivery_date=(now() at time zone 'Asia/Kolkata')::date");
  await page.locator('.pager', { hasText: `of ${n}` }).waitFor(); pass++;
  await btn('Tomorrow').click(); await page.waitForURL(/date=/); await page.locator('.pager').waitFor();
  await go('/deliveries/?rider=none&slot=Lunch'); await page.locator('tbody tr').first().waitFor();
  eq(await page.locator('tbody tr', { hasText: 'None yet' }).count(), await page.locator('tbody tr').count(), 'the filter for meals without a rider works');
  await page.locator('tbody tr').first().getByRole('button', { name: /Update/ }).click(); await fill({ 'New status': 'READY_FOR_DISPATCH' }); await save('Save', 'Saved. The app'); pass++;
});
await step('extend plan', async () => {
  await go('/subscriptions/?q=Ananya');
  const id = sql(`select id from subscriptions where user_id='${A(34)}'`), end = sql(`select (expiry_date at time zone 'Asia/Kolkata')::date from subscriptions where id='${id}'`);
  await btn(/Ananya Joshi/).click(); await btn('Extend plan').click();
  await fill({ 'New end date': end, Reason: 'Kitchen was closed' }); await dialog().getByRole('button', { name: 'Extend plan' }).click();
  await dialog().getByText('Choose a date after the current end.').waitFor(); pass++;
  const later = sql(`select '${end}'::date + 5`);
  await fill({ 'New end date': later }); await save('Extend plan', 'New end date saved');
  ok(new Date((await call(c4, `subscriptions?select=expiry_date&id=eq.${id}`)).body[0].expiry_date).toLocaleDateString('en-CA', { timeZone: 'Asia/Kolkata' }) === later, 'the customer app sees the new end date');
});
await step('support', async () => {
  await go('/support/'); await btn(/Aarav Sharma/).click();
  await fill({ Status: 'closed', 'Note for the team': 'Called and said sorry' }); await save('Save', 'Saved');
  eq(sql("select status||':'||admin_note from support_tickets where name='Aarav Sharma'"), 'closed:Called and said sorry', 'the ticket is closed');
  ok(!JSON.stringify((await call(await token('customer1@dev.local'), 'support_tickets?select=*')).body).includes('said sorry'), 'customers cannot read the team note');
});

// ---------- People
await step('customers', async () => {
  await go('/customers/'); await btn('Add customer').click();
  await fill({ 'Full name': 'Test Customer', 'Mobile number': '12345', Email: 'new.customer@' });
  await dialog().getByRole('button', { name: 'Add customer' }).click();
  await dialog().getByText('Enter a 10-digit mobile number.').waitFor(); await dialog().getByText('Enter a valid email address.').waitFor(); pass++;
  eq(await dialog().getByLabel(/password/i).count(), 0, 'no password is asked for a customer');
  await fill({ 'Mobile number': '9800000101', Email: 'new.customer@dev.local' }); await dialog().getByRole('button', { name: 'Add customer' }).click();
  await dialog().getByText('This mobile number already has a TIFBOX account.').waitFor(); pass++;
  await fill({ 'Mobile number': '+91 98111 22233', 'Full name': 'R2D2' }); await dialog().getByRole('button', { name: 'Add customer' }).click();
  await dialog().getByText('Enter the full name, using letters only.').waitFor(); pass++;
  await fill({ 'Full name': 'Test Customer' }); await dialog().getByRole('button', { name: 'Add customer' }).click();
  await page.getByRole('heading', { level: 1, name: 'Test Customer' }).waitFor();
  const id = sql("select id from profiles where email='new.customer@dev.local'");
  eq(sql(`select role||':'||phone||':'||(select count(*) from profiles where id='${id}') from profiles where id='${id}'`), 'customer:9811122233:1', 'the customer has one profile with a clean number');
  const mine = await byCode('9811122233');
  eq((await call(mine, 'profiles?select=id,full_name')).body[0]?.full_name, 'Test Customer', 'the new customer signs in by code to the same account');
  eq(sql("select count(*) from profiles where phone like '%9811122233'"), 1, 'and there is no second one');
  eq(lastAudit('CUSTOMER_ADDED'), 1, 'adding them is in the log');
  await page.locator('.facts div', { hasText: 'Added by' }).getByText('(TIFBOX)').waitFor(); pass++;
  await btn('Edit').click(); await fill({ 'Full name': 'Renamed Customer' }); await save('Save', 'Saved'); await page.getByRole('heading', { level: 1, name: 'Renamed Customer' }).waitFor(); pass++;
  await btn('Change wallet').click(); await fill({ Change: 'debit', Amount: '10', Reason: 'Test' }); await dialog().getByRole('button', { name: 'Save change' }).click(); await dialog().getByText('They only have ₹0.').waitFor(); pass++;
  await fill({ Change: 'credit', Amount: '150' }); await save('Save change', 'Wallet updated'); await page.locator('.facts').getByText('₹150').first().waitFor();
  eq((await call(mine, `profiles?select=wallet_balance`)).body[0].wallet_balance, 150, 'the app shows the wallet money');
  await page.locator('.card', { hasText: 'Monthly limit' }).getByRole('button', { name: 'Change', exact: true }).click(); await fill({ 'Let this customer': true, 'Orders per month': '4' }); await save('Save', 'Pay later setting saved');
  eq(sql(`select is_enabled||':'||monthly_limit||':'||(select available_credits from user_monthly_pay_later_credits where user_id='${id}') from user_credit_settings where user_id='${id}'`), 'true:4:4', 'pay later is on with 4 orders');
  await btn('Block').click(); await dialog().getByLabel('Reason').fill('Test block'); await save('Block account', 'Account blocked');
  const r = await fn(mine, 'customer_place_order', { p_request_id: crypto.randomUUID(), p_vendor_id: 'b0000000-0000-4000-8000-000000000001', p_plan_id: sql("select id from plans where type='trial' limit 1"), p_meal_type: 'OFFICE', p_slots: ['lunch'], p_start_date: sql('select current_date+2'), p_address_id: 'd0000000-0000-4000-8000-000000000001', p_plan_price: 90, p_expected_total: 90 });
  ok(JSON.stringify(r.body).includes('ACCOUNT_BLOCKED'), 'a blocked customer cannot order', JSON.stringify(r.body));
  await btn('Unblock').click(); await save('Unblock', 'Account unblocked');
  eq(await btn('Set new password').count(), 0, 'customers have no password to set');
});
await step('give meals', async () => {
  await go(`/customers/view/?id=${A(46)}`); await btn('Give meals').click();
  await dialog().getByLabel('Price taken').locator('option').nth(2).waitFor({ state: 'attached' });
  await fill({ Kitchen: { label: 'Annapurna Rasoi' }, 'Price taken': { label: 'Weekly One-Time' }, 'Number of meals': '3', Reason: 'Goodwill' }); await save('Give meals', 'Meals planned');
  eq(sql(`select count(*) from meals_ledger where user_id='${A(46)}' and is_credit_meal`), 3, 'three meals are planned');
});
let newKitchen;
await step('new kitchen', async () => {
  await go('/kitchens/new/');
  const f = async (l, v) => page.getByLabel(l, { exact: false }).first().fill(v);
  await btn('Add kitchen').click(); await page.getByText('Enter kitchen name.').waitFor(); pass++;
  await f('Kitchen name', 'Test Rasoi'); await f('Contact person', 'Radha'); await f('Mobile number', '9811100001'); await f('Area', 'Malviya Nagar');
  await f('Locality', 'Malviya Nagar'); await page.getByLabel('Address', { exact: true }).fill('9 Test Marg'); await f('Pincode', '302017'); await f('Latitude', '26.854'); await f('Longitude', '7.5'); await f('Email', 'rasoi@dev.local'); await f('First password', 'Tifbox-dev-1');
  await btn('Add kitchen').click(); await page.getByText('This is not in India').waitFor(); pass++;
  await f('Longitude', '75.807'); await btn('Add kitchen').click();
  await page.getByRole('heading', { level: 1, name: 'Test Rasoi' }).waitFor({ timeout: 15000 });
  newKitchen = sql("select id from vendors where name='Test Rasoi'");
  eq(sql(`select (select count(*) from vendor_locations where vendor_id='${newKitchen}')||':'||(select role from profiles p join vendors v on v.profile_id=p.id where v.id='${newKitchen}')||':'||(select count(*) from vendors where profile_id=(select profile_id from vendors where id='${newKitchen}'))`), '1:vendor:1', 'one kitchen, one outlet, one kitchen account');
  const quotes = async () => (await fn(c4, 'customer_plan_quotes', { p_vendor_id: newKitchen, p_meal_type: 'OFFICE', p_lat: 26.855, p_lng: 75.807, p_address: 'Malviya Nagar, 302017' })).body;
  const plan = (await quotes()).find((x) => x.plan_type === 'weekly' && x.meals_per_day === 1); ok(plan, 'the app offers plans from the new kitchen');
  await page.getByLabel(`${plan.plan_name}, Office, customer pays`).fill('555'); await page.getByLabel(`${plan.plan_name}, Office, kitchen gets`).fill('600'); await btn('Save prices').click(); await page.getByText('the kitchen gets more than the customer pays').waitFor(); pass++;
  await page.getByLabel(`${plan.plan_name}, Office, kitchen gets`).fill('400'); await btn('Save prices').click(); await page.getByText('Prices saved').waitFor();
  eq((await quotes()).find((x) => x.plan_id === plan.plan_id).price, 555, 'the app shows the new kitchen price');
  await page.getByLabel(`${plan.plan_name}, Office, customer pays`).fill(''); await page.getByLabel(`${plan.plan_name}, Office, kitchen gets`).fill(''); await btn('Save prices').click(); for (let i = 0; i < 20 && Number((await quotes()).find((x) => x.plan_id === plan.plan_id).price) !== Number(plan.price); i++) await page.waitForTimeout(250);
  eq((await quotes()).find((x) => x.plan_id === plan.plan_id).price, plan.price, 'removing the price goes back to the normal one');
});
await step('kitchen details', async () => {
  const at = `/kitchens/view/?id=${newKitchen}`;
  await go(at); await btn('Edit').click(); await fill({ Cuisine: 'Marwari' }); await save('Save', 'Kitchen saved'); await page.getByText('Marwari').waitFor(); pass++;
  await btn('Bank details').click(); await fill({ 'Account number': '1234567890', IFSC: 'bad' }); await dialog().getByRole('button', { name: 'Save' }).click(); await dialog().getByText('Enter an 11-character IFSC.').waitFor(); await fill({ IFSC: 'hdfc0001234' }); await save('Save', 'Bank details saved');
  eq(sql(`select payout_details->>'ifsc' from vendors where id='${newKitchen}'`), 'HDFC0001234', 'bank details are stored');
  ok((await call(c4, `vendors?select=payout_details&id=eq.${newKitchen}`)).status >= 400, 'customers cannot read bank details');
  await go(`${at}&tab=outlets`); await btn('Add hours').click(); eq((await dialog().locator('select option').allTextContents()).filter((t) => t === 'Breakfast').length, 0, 'breakfast hours cannot be added'); await fill({ From: '13:30', Until: '12:30' }); await dialog().getByRole('button', { name: 'Save' }).click(); await dialog().getByText('This must be after the start.').waitFor(); await fill({ From: '12:00', Until: '13:00' }); await save('Save', 'Hours saved');
  eq(sql(`select start_time from vendor_slots where vendor_id='${newKitchen}'`), '12:00:00', 'hours are stored');
  await btn('Add outlet').click(); await fill({ 'Outlet name': 'Second', Address: '1 New Road', Pincode: '302001', Latitude: '26.9', Longitude: '75.8', 'Main outlet': true }); await save('Save', 'Outlet saved');
  eq(sql(`select string_agg(name,',') from vendor_locations where vendor_id='${newKitchen}' and is_default`), 'Second', 'there is one main outlet');
  await go(`${at}&tab=meals`); await btn('Add meal').click(); await fill({ Name: 'Test Thali', Type: 'OFFICE', Price: '100', 'Offer price': '90' });
  await dialog().locator('input[type=file]').setInputFiles({ name: 'x.txt', mimeType: 'text/plain', buffer: Buffer.from('x') }); await dialog().getByText('Choose a JPG, PNG or WebP picture.').waitFor(); pass++;
  await dialog().locator('input[type=file]').setInputFiles(`${ROOT}public/icon-32.png`); await dialog().getByAltText('Selected picture').waitFor(); await save('Save', 'Meal saved');
  ok(sql(`select image_url from vendor_meals where vendor_id='${newKitchen}'`).includes('/meal-images/meals/'), 'the picture is uploaded to the same bucket');
  await go(`/kitchens/view/?id=b0000000-0000-4000-8000-000000000001&tab=photos`); await go(at); await btn('Switch off').click(); await save('Switch off', 'Kitchen switched off');
  ok(!(await fn(c4, 'customer_plan_quotes', { p_vendor_id: newKitchen, p_meal_type: 'OFFICE', p_lat: 26.855, p_lng: 75.807 })).body.length, 'the app stops offering it');
  await go('/kitchens/?state=waiting'); await page.getByRole('link', { name: /Shree Bhojanalaya/ }).click(); await btn('Approve').click(); await page.getByText('Kitchen approved').waitFor(); eq(sql("select is_approved from vendors where name='Shree Bhojanalaya'"), 't', 'the kitchen is approved');
  const v = sql('select vendor_id from vendor_images limit 1'); await go(`/kitchens/view/?id=${v}&tab=photos`); await btn('Approve').click(); await page.getByText('Photo is now shown').waitFor(); eq(sql(`select approved from vendor_images where vendor_id='${v}'`), 't', 'the photo is approved');
  await btn('Remove photo').click(); await save('Remove photo', 'Photo removed'); eq(sql(`select count(*) from vendor_images where vendor_id='${v}'`), 0, 'the photo is removed');
});
await step('payout', async () => {
  await go('/payouts/'); await btn('Record payout').click(); await dialog().getByLabel('Kitchen').locator('option').nth(2).waitFor({ state: 'attached' }); await fill({ Kitchen: { label: 'Maa Ki Rasoi' }, Amount: '1,000' }); await dialog().getByRole('button', { name: 'Record payout' }).click(); await dialog().getByText('Enter a number.').waitFor(); await fill({ Amount: '1000.50', 'Bank or UPI': 'UTR9' }); await save('Record payout', 'Payout recorded');
  eq(sql("select amount||':'||(created_by is not null) from vendor_payouts where reference_id='UTR9'"), '1000.50:true', 'the payout is stored with who recorded it');
});
await step('riders', async () => {
  await go('/riders/'); await btn('Add rider').click(); await dialog().getByLabel('Jagatpura').waitFor(); await fill({ 'Full name': 'New Rider', 'Mobile number': '9811100002', Jagatpura: true, Email: 'rider9@dev.local', 'First password': 'Tifbox-dev-1' }); await dialog().getByRole('button', { name: 'Add rider' }).click(); await page.getByRole('heading', { level: 1, name: 'New Rider' }).waitFor();
  eq(sql("select role||':'||assigned_areas::text||':'||max_active_orders from profiles where email='rider9@dev.local'"), 'delivery:["Jagatpura"]:5', 'the rider has a role, area and limit');
  await btn('Set on duty').click(); await btn('Set off duty').waitFor(); eq(sql("select is_on_duty from profiles where email='rider9@dev.local'"), 't', 'the rider is on duty');
  await btn('Edit').click(); await fill({ 'Licence number': 'RJ14 2020', 'Orders at once': '9' }); await save('Save', 'Rider saved'); eq(sql("select max_active_orders||(delivery_details->>'license_number') from profiles where email='rider9@dev.local'"), '9RJ14 2020', 'rider changes are stored');
});
await step('boxes', async () => { await go('/boxes/'); await btn('Correct').click(); await fill({ Returned: '20', 'Reason for': 'Counted again' }); await dialog().getByRole('button', { name: 'Save' }).click(); await dialog().getByText('More boxes than were taken.').waitFor(); await fill({ Returned: '14', Status: 'closed' }); await save('Save', 'Box record saved'); eq(sql("select returned_count||':'||status from tiffin_handovers"), '14:closed', 'the box count is corrected'); });
await step('team', async () => {
  await go('/team/'); await btn('Add admin').click(); await fill({ 'Full name': 'Second Admin', Email: 'admin2@dev.local', 'First password': 'Tifbox-dev-1' }); await save('Add admin', 'Admin added'); eq(sql("select role from profiles where email='admin2@dev.local'"), 'admin', 'the new admin has the admin role');
  await page.locator('tr', { hasText: 'Second Admin' }).getByRole('button', { name: 'Block' }).click(); await dialog().getByLabel('Reason').fill('Test'); await save('Block account', 'Account blocked');
  const other = await (await browser.newContext()).newPage(); await signIn(other, 'admin2@dev.local'); await other.getByText('This admin account is switched off.').waitFor(); pass++; await other.context().close();
  await page.locator('tr', { hasText: 'Second Admin' }).getByRole('button', { name: 'Unblock' }).click(); await save('Unblock', 'Account unblocked');
  // An ordinary admin sees the team but can change nobody there, and the database says the same.
  const second = await (await browser.newContext()).newPage(); await signIn(second, 'admin2@dev.local'); await second.getByRole('link', { name: 'Orders' }).first().waitFor(); await second.goto(BASE + '/team/'); await second.locator('tr', { hasText: 'Meera' }).waitFor();
  eq(await second.getByRole('button', { name: /Add admin|Make owner|Remove as owner|^Block$/ }).count(), 0, 'an ordinary admin cannot manage admins');
  await page.evaluate(() => localStorage.setItem('tifbox-admin-used', String(Date.now())));
  await second.evaluate(() => localStorage.setItem('tifbox-admin-used', String(Date.now() - 3 * 60 * 60_000))); await second.reload(); await second.getByText('was not used for two hours').waitFor(); pass++; await second.context().close();
  await page.locator('tr', { hasText: 'Second Admin' }).getByRole('button', { name: 'Make owner' }).click(); await save('Make owner', 'They are an owner now'); eq(sql("select super_admin from profiles where email='admin2@dev.local'"), 't', 'an owner can add an owner');
  await page.locator('tr', { hasText: 'Second Admin' }).getByRole('button', { name: 'Remove as owner' }).click(); await save('Remove as owner', 'no longer an owner'); eq(sql("select super_admin from profiles where email='admin2@dev.local'"), 'f', 'and take it back');
  ok(!(await page.locator('tr', { hasText: 'Meera' }).getByRole('button', { name: 'Block' }).count()), 'an admin cannot block themselves');
});

// ---------- What the audit of December 2026 added
const day = (n) => sql(`select (now() at time zone 'Asia/Kolkata')::date + ${n}`);
await step('pause from the app and from the panel', async () => {
  const sub = sql(`select id from subscriptions where user_id='${A(35)}' limit 1`), c5 = await token('customer5@dev.local');
  const d = sql(`select delivery_date from meals_ledger where subscription_id='${sub}' and status='scheduled' and delivery_date > '${day(1)}' order by 1 limit 1`), slot = sql(`select slot from meals_ledger where subscription_id='${sub}' and delivery_date='${d}' limit 1`);
  const r = await fn(c5, 'bulk_toggle_meal_hold_idempotent', { p_user_id: A(35), p_delivery_date: d, p_slots: [slot], p_action_type: 'HOLD', p_action_id: crypto.randomUUID(), p_actor_id: A(35), p_extras: {} }); ok(r.body.success, 'the customer pauses a meal in the app', JSON.stringify(r.body));
  await go('/subscriptions/?q=Rohan&status=paused'); await page.locator('tbody tr', { hasText: 'Partly paused' }).waitFor(); pass++; await page.locator('tbody tr', { hasText: '1 paused' }).waitFor(); pass++;
  await btn(/Rohan Mehta/).click(); await dialog().getByText('1 meal to come').waitFor(); pass++;
  await dialog().getByRole('button', { name: 'Pause or resume' }).click(); await fill({ Change: 'RESUME', From: d, Until: d }); await save('Save', 'Saved. The customer');
  eq((await call(c5, `meals_ledger?select=status&subscription_id=eq.${sub}&delivery_date=eq.${d}`)).body[0].status, 'scheduled', 'the app sees the meal resumed by the team');
});
await step('plan a missed meal again', async () => {
  const sub = sql(`select id from subscriptions where user_id='${A(35)}' limit 1`), c5 = await token('customer5@dev.local'), n = () => Number(sql(`select count(*) from meals_ledger where subscription_id='${sub}' and status='scheduled'`)), before = n();
  sql(`update meals_ledger set status='held', delivery_date='${day(-1)}' where id=(select id from meals_ledger where subscription_id='${sub}' and status='scheduled' order by delivery_date desc limit 1)`);
  await go('/subscriptions/?q=Rohan'); await page.locator('tbody tr', { hasText: '1 not planned' }).waitFor(); pass++; await btn(/Rohan Mehta/).click(); await dialog().getByText('1 missed while paused').waitFor(); pass++;
  await dialog().getByRole('button', { name: 'Plan meals' }).click(); await fill({ 'Number of meals': '5', Reason: 'Missed while paused' }); await dialog().getByRole('button', { name: 'Plan meals' }).click(); await dialog().getByText('Only 1 are left').waitFor(); pass++;
  await fill({ 'Number of meals': '1', 'First day': day(40) }); await save('Plan meals', 'Meals planned'); eq(n(), before, 'the meal has a day again');
  eq((await call(c5, `meals_ledger?select=vendor_id,address_id&subscription_id=eq.${sub}&delivery_date=eq.${day(40)}`)).body.length, 1, 'the customer app sees it');
});
await step('one meal: cash due, late cash entry, box returned', async () => {
  const m = sql(`select m.id||' '||o.id||' '||o.amount from meals_ledger m join orders o on o.id=m.order_id join profiles p on p.id=o.user_id where o.payment_status='PENDING' and lower(o.payment_method)='cod' and m.delivery_partner_id is not null and m.status::text in ('scheduled','ACCEPTED','PREPARING','READY_FOR_DISPATCH') and coalesce(m.pending_amount,0)=0 and m.delivery_date='${day(0)}' and m.id=(select id from meals_ledger where order_id=o.id and delivery_date='${day(0)}' and status::text not in ('cancelled','held') order by slot limit 1) limit 1`).split(' ');
  ok(m.length === 3, 'there is an unpaid order today'); const amount = Number(m[2]), [meal, order] = m;
  await go(`/deliveries/?q=${order.slice(0, 8)}`); await page.locator('tbody tr', { hasText: `₹${amount.toLocaleString('en-IN')}` }).first().waitFor(); pass++;
  await go(`/orders/view/?id=${order}`); const row = page.locator('main table tbody tr', { has: page.getByRole('button', { name: 'Update' }) }).first(); await row.waitFor();
  sql(`select set_config('request.jwt.claim.sub','${A('01')}',false), set_config('request.jwt.claim.role','authenticated',false), panel_set_meal_status('${meal}','DELIVERED')`); await page.reload();
  const done = page.locator('main table tbody tr', { hasText: 'Delivered' }).first(); await done.getByRole('button', { name: 'Update' }).click();
  await fill({ 'New status or change': 'CASH', 'Why it is': 'Rider phone was off' }); await save('Save', 'Saved. The app');
  eq(sql(`select payment_status from orders where id='${order}'`), 'PAID', 'the order is paid after the cash is entered'); eq(sql(`select (delivery_partner_id is not null)||':'||reference_id from cash_collections where order_id='${order}'`), 'true:Admin: Rider phone was off', 'it counts as the rider’s collection and says who entered it');
  await page.reload(); await done.getByRole('button', { name: 'Update' }).click(); await fill({ 'New status or change': 'RETURNED' }); await save('Save', 'Saved. The app'); await page.locator('main table tbody tr', { hasText: 'Box returned' }).first().waitFor(); pass++;
});
await step('rider cover and a rider for one meal', async () => {
  const n = Number(sql(`select count(*) from meals_ledger where delivery_date='${day(1)}' and delivery_partner_id='${A(11)}' and _tifbox_rank(status::text)<5`)); ok(n > 0, 'the rider has meals tomorrow');
  await go(`/deliveries/?date=${day(1)}`); await btn(/Hand over a rider/, false).click(); await dialog().getByLabel('To').locator('option', { hasText: 'Suresh Meena' }).waitFor({ state: 'attached' });
  const pick = async (label, name) => dialog().getByLabel(label).selectOption(await dialog().getByLabel(label).locator('option', { hasText: name }).getAttribute('value')); await pick('From', 'Ramesh Kumar'); await pick('To', 'Suresh Meena'); await save('Hand over', 'Meals handed over');
  eq(sql(`select count(*) from meals_ledger where delivery_date='${day(1)}' and delivery_partner_id='${A(11)}' and _tifbox_rank(status::text)<5`), 0, 'they moved'); ok(Number(sql(`select count(*) from meals_ledger where delivery_date='${day(2)}' and delivery_partner_id='${A(11)}'`)) > 0, 'other days did not');
  const other = sql(`select order_id from meals_ledger m where delivery_date='${day(1)}' and delivery_partner_id='${A(13)}' and exists (select 1 from orders o where o.id=m.order_id and o.delivery_partner_id='${A(11)}') limit 1`); eq((await call(await token('rider3@dev.local'), `orders?select=id&id=eq.${other}`)).body.length, 1, 'the covering rider can open the order');
});
await step('address', async () => {
  await go(`/customers/view/?id=${A(35)}&tab=addresses`); await btn('Add address').click(); await fill({ Name: 'Work', 'House, floor': '7 Tower Road', Landmark: 'Near the clock', Pincode: '302017', Latitude: '26.8561', Longitude: '75.8071' }); await save('Save address', 'Address saved'); await page.locator('tbody tr', { hasText: '7 Tower Road, Near the clock' }).waitFor(); pass++;
  const c5 = await token('customer5@dev.local'); eq((await call(c5, 'addresses?select=id&details=eq.7 Tower Road')).body.length, 1, 'the app lists the new address');
  await go(`/orders/view/?id=${orderOf(5)}`); await btn('Change address').click(); await dialog().getByLabel('Address').locator('option', { hasText: 'Tower' }).waitFor({ state: 'attached' }); await dialog().getByLabel('Address').selectOption(await dialog().getByLabel('Address').locator('option', { hasText: 'Tower' }).getAttribute('value')); await save('Change address', 'Address changed');
  await page.locator('.facts div', { hasText: '7 Tower Road' }).waitFor(); pass++; ok((await call(c5, `orders?select=customer_address&id=eq.${orderOf(5)}`)).body[0].customer_address.startsWith('7 Tower Road'), 'the app and the rider see the new address');
});
await step('message, reply and review', async () => {
  await go(`/customers/view/?id=${A(34)}`); await btn('Send message').click(); await fill({ Title: 'About lunch', Message: 'It will be 10 minutes late.' }); await save('Send message', 'Message sent'); eq((await call(c4, 'notifications?select=body&title=eq.About lunch')).body[0]?.body, 'It will be 10 minutes late.', 'one customer gets the message'); eq(sql("select count(*) from notifications where title='About lunch'"), 1, 'and nobody else');
  await go('/support/'); await btn(/Aarav Sharma/).click(); await fill({ 'Reply in the app': 'Sorry, we have fixed it.' }); await save('Save', 'Saved.'); eq((await call(await token('customer1@dev.local'), 'notifications?select=body&title=eq.Reply from TIFBOX support')).body[0]?.body, 'Sorry, we have fixed it.', 'the reply is in the app');
  const v = sql("select m.vendor_id||' '||count(*) from meal_ratings r join meals_ledger m on m.id=r.meal_id where m.vendor_id is not null group by 1 limit 1".replace('group by 1', 'group by m.vendor_id')).split(' '), shown = async () => (await fn(c4, 'kitchen_reviews', { p_vendor_id: v[0] })).body.length, before = await shown();
  await go(`/reviews/?kitchen=${v[0]}`); await btn('Hide').first().click(); await dialog().getByLabel('Reason').fill('Private details'); await save('Hide review', 'Review hidden'); eq(await shown(), before - 1, 'the app stops showing the review'); await btn('Show').first().click(); await page.getByText('shown in the app again').waitFor(); eq(await shown(), before, 'and shows it again');
});
await step('sign-in number, meals owed, close account', async () => {
  const id = sql("select id from profiles where email='new.customer@dev.local'"); eq(sql(`select phone from auth.users where id='${id}'`), '919811122233', 'a customer added here can sign in to the app by phone');
  await go(`/customers/view/?id=${id}`); await btn('Set sign-in number').click(); await fill({ 'Mobile number': '98000 00101' }); await dialog().getByRole('button', { name: 'Save number' }).click(); await dialog().getByText('already used by another account').waitFor(); pass++; await fill({ 'Mobile number': '98111 22244' }); await save('Save number', 'Sign-in number saved'); eq(sql(`select phone from auth.users where id='${id}'`), '919811122244', 'the sign-in number changes');
  await go(`/customers/view/?id=${A(46)}`); const owed = sql(`select outstanding_amount from user_credits where user_id='${A(46)}'`); ok(Number(owed) > 0, 'the given meals are owed'); eq(sql(`select count(*) from meals_ledger where user_id='${A(46)}' and is_credit_meal and vendor_id is null`), 0, 'and have a kitchen'); await page.locator('.card', { hasText: 'Monthly limit' }).getByRole('button', { name: 'Record payment' }).click(); await fill({ 'Reference or note': 'Paid at the door' }); await save('Record payment', 'Payment recorded'); eq(sql(`select round(outstanding_amount::numeric,2)=0 from user_credits where user_id='${A(46)}'`), 't', 'nothing is owed any more');
  await btn('Close account').click(); await dialog().getByLabel('Reason').fill('Asked in the app'); await dialog().getByRole('button', { name: 'Close account for good' }).click(); await page.locator('.toast', { hasText: 'Meals are still planned' }).waitFor(); pass++;
  sql(`update profiles set wallet_balance=0 where id='${id}'`); await go(`/customers/view/?id=${id}`); await btn('Close account').click(); await dialog().getByLabel('Reason').fill('Asked in the app'); await save('Close account for good', 'Account closed'); await page.getByRole('heading', { level: 1, name: 'Closed account' }).waitFor(); pass++; ok(!(await btn('Edit').count()), 'a closed account cannot be changed'); eq(await btn('Set sign-in number').count(), 0, 'nor signed in to');
  const again = await byCode('9811122244'); ok(!again || (await call(again, 'profiles?select=id')).body[0]?.id !== id, 'the number does not open the closed account');
});

// ---------- Kitchens at work: people and days without deliveries
await step('what a kitchen adds is in the panel', async () => {
  const k = await token('kitchen1@dev.local');
  eq((await fn(k, 'kitchen_add_customer', { p_name: 'Gita Devi', p_phone: '9811100002', p_address: null })).status, 200, 'a kitchen adds a customer');
  eq((await fn(k, 'kitchen_save_rider', { p_id: null, p_name: 'Ravi Kumar', p_phone: '9811100003', p_vehicle: 'Bike', p_licence: null })).status, 200, 'and a rider');
  const kitchen = sql("select name from vendors where id='b0000000-0000-4000-8000-000000000001'");
  await go('/customers/?q=Gita'); await page.getByText('Gita Devi').first().click(); await page.locator('.facts div', { hasText: 'Added by' }).getByText(kitchen).waitFor(); pass++;
  await go('/riders/'); await page.getByText('Ravi Kumar').first().click(); await page.locator('.facts div', { hasText: 'Added by' }).getByText(kitchen).waitFor(); await page.locator('.facts div', { hasText: 'Kitchens' }).getByText(kitchen).waitFor(); pass++;
  await go('/activity/?q=rider added'); await page.locator('tbody tr', { hasText: 'Rider added' }).first().waitFor(); pass++;
  for (const [who, name] of [['kitchen2', 'admin_add_customer'], ['customer1', 'kitchen_add_customer'], ['rider1', 'kitchen_add_customer']]) ok((await fn(await token(`${who}@dev.local`), name, { p_name: 'No One', p_phone: '9811100099' })).status >= 400, `${who} cannot use ${name}`);
});
await step('meal hold', async () => {
  const k = 'b0000000-0000-4000-8000-000000000001', day = (n) => sql(`select (now() at time zone 'Asia/Kolkata')::date + ${n}`);
  const sub = sql(`select s.id from subscriptions s join orders o on o.id=s.order_id where o.vendor_id='${k}' and s.status='active' and s.expiry_date>now()+interval '5 days' and (select count(*) from meals_ledger m where m.subscription_id=s.id and m.delivery_date between '${day(2)}' and '${day(4)}' and lower(m.status::text) in ('scheduled','accepted')) >= 3 limit 1`);
  const who = sql(`select p.full_name from subscriptions s join profiles p on p.id=s.user_id where s.id='${sub}'`);
  const state = () => sql(`select (expiry_date at time zone 'Asia/Kolkata')::date||' '||remaining_meals||' '||total_meals from subscriptions where id='${sub}'`).split(' ');
  const was = state();
  await go(`/kitchens/view/?id=${k}&tab=holds`); await page.getByText('Never on hold').waitFor(); await btn('Hold deliveries').click();
  await fill({ 'First day': day(4), 'Last day': day(2), Reason: 'x' }); await dialog().getByRole('button', { name: 'Hold deliveries' }).click();
  await dialog().getByText('This must not be before the first day.').waitFor(); await dialog().getByText('Use at least 3 characters.').waitFor(); pass++;
  await fill({ 'First day': day(2), 'Last day': day(4), Reason: 'Family wedding' }); await save('Hold deliveries', 'On hold');
  await page.locator('tbody tr', { hasText: 'Family wedding' }).getByText('Planned').waitFor(); pass++;
  const now = state();
  eq(now.slice(1).join(), was.slice(1).join(), 'no meal is used up'); eq(now[0], sql(`select '${was[0]}'::date + 3`), 'the plan ends three days later');
  eq(sql(`select count(*) from meals_ledger where subscription_id='${sub}' and delivery_date between '${day(2)}' and '${day(4)}' and lower(status::text)='scheduled'`), 0, 'nothing is planned on those days');
  await btn('Hold deliveries').click(); await fill({ 'First day': day(3), 'Last day': day(3), Reason: 'Again' }); await dialog().getByRole('button', { name: 'Hold deliveries' }).click(); await dialog().getByText(/already on hold/).waitFor(); pass++; await page.keyboard.press('Escape');
  eq(state()[0], now[0], 'a second hold on the same days adds nothing');
  await go(`/subscriptions/?status=hold&q=${encodeURIComponent(who)}`); await page.locator('tbody tr', { hasText: who }).first().getByRole('button').first().click();
  await dialog().getByText('Family wedding').first().waitFor(); await dialog().getByText('3 days added to the end of this plan.').waitFor(); pass++;
  await go(`/kitchens/view/?id=${k}&tab=holds`); await btn('Start again').click(); await fill({ 'Deliver again from': day(2) }); await save('Start again', 'Saved');
  eq(state().join(), was.join(), 'taking it back gives the plan its old end'); await page.locator('tbody tr', { hasText: 'Family wedding' }).getByText('Taken back').waitFor(); pass++;
  eq(lastAudit('MEALS_HELD') + lastAudit('MEALS_RESUMED_BY_KITCHEN'), '11', 'both are in the log');
});
await step('what a kitchen sells', async () => {
  const k = 'b0000000-0000-4000-8000-000000000002', quotes = async () => (await fn(c4, 'customer_plan_quotes', { p_vendor_id: k, p_meal_type: 'OFFICE', p_lat: 26.855, p_lng: 75.807 })).body.some((x) => x.plan_name === 'Trial Plan');
  await go(`/kitchens/view/?id=${k}`); await page.locator('.card', { hasText: 'In the customer app now' }).getByText(/plans, from/).first().waitFor(); pass++;
  ok(await quotes(), 'the kitchen sells the trial'); await go(`/kitchens/view/?id=${k}&tab=meals`); const box = page.getByLabel('Trial Plan, Office, offered'); await box.waitFor(); await box.click(); await page.getByText('no longer offers the plan').waitFor(); ok(!(await quotes()), 'the app hides the plan for this kitchen'); await box.click(); await page.getByText('can buy this plan').waitFor(); ok(await quotes(), 'and offers it again');
  await go('/meals/?tab=types'); await btn('Healthy').click(); await fill({ Description: 'Light and fresh' }); await save('Save', 'Meal type saved'); eq(sql("select description from meal_category_settings where upper(meal_type)='HEALTHY'"), 'Light and fresh', 'the meal type text is stored');
});
await step('find by a phone number as it is shown', async () => { await go('/customers/'); await page.getByLabel('Name, phone or email').fill('98000 00104'); await page.locator('tbody tr', { hasText: 'Ananya Joshi' }).waitFor(); await page.getByLabel('Name, phone or email').fill('+91 98000 00104'); await page.waitForTimeout(900); eq(await page.locator('tbody tr', { hasText: 'Ananya Joshi' }).count(), 1, 'numbers are found with spaces and +91'); });

// ---------- Money
await step('pay later', async () => {
  await go('/pay-later/'); await btn('Approve').click(); await save('Approve', 'Request approved'); eq(sql(`select payment_status||':'||credit_request_status from orders where user_id='${A(45)}'`), 'PAY_LATER:APPROVED', 'the request is approved'); eq(sql(`select available_credits from user_monthly_pay_later_credits where user_id='${A(45)}'`), 9, 'one monthly order is used');
  await btn('Waiting for payment').click(); await btn('Record payment').click(); await fill({ 'Paid by': 'upi', Reference: 'UPI1' }); await save('Record ₹80', 'Payment recorded'); eq(sql(`select payment_status from orders where user_id='${A(45)}'`), 'PAID', 'the order is paid');
});
await step('wallet page', async () => { await go('/wallet/'); await btn('Change a wallet').click(); await dialog().getByLabel('Name, phone or email').fill('Diya'); await dialog().getByRole('button', { name: /Diya Agarwal/ }).click(); await fill({ Amount: '20', Reason: 'Referral reward' }); await save('Save change', 'Wallet updated'); await page.locator('tbody tr', { hasText: 'Referral reward' }).waitFor(); pass++; });
await step('reports add up', async () => {
  await go('/reports/'); const total = Number(sql("select coalesce(sum(amount+coalesce(wallet_used,0)),0) from orders where lower(status::text) not in ('cancelled','rejected','refunded') and (created_at at time zone 'Asia/Kolkata')::date > (now() at time zone 'Asia/Kolkata')::date - 30"));
  await page.locator('.figure', { hasText: 'Order value' }).waitFor(); eq((await page.locator('.figure', { hasText: 'Order value' }).locator('strong').textContent()).replace(/[^\d.]/g, ''), total, 'order value matches the database');
  eq((await page.locator('.figure', { hasText: 'Cash collected' }).locator('strong').textContent()).replace(/[^\d.]/g, ''), Number(sql('select sum(amount) from cash_collections')), 'cash matches the database'); eq((await page.locator('.figure', { hasText: 'Refunded' }).locator('strong').textContent()).replace(/[^\d.]/g, ''), 87, 'refunds match');
  const [file] = await Promise.all([page.waitForEvent('download'), btn('Export').click()]); ok(file.suggestedFilename().startsWith('tifbox-sales-'), 'the sales report downloads');
  await btn('Weekly').click(); await page.getByText(/Week of/).first().waitFor({ state: 'attached' }); pass++;
  await btn('Cooking list').click(); await page.locator('tbody tr').first().waitFor(); const cook = (await page.locator('tbody td:last-child').allTextContents()).reduce((s, x) => s + Number(x), 0); eq(cook, sql("select count(*) from meals_ledger where delivery_date=(now() at time zone 'Asia/Kolkata')::date and lower(status::text) not in ('cancelled','rejected','held','refunded')"), 'the cooking list has every meal of the day');
});

// ---------- What is sold
await step('plans', async () => {
  await go('/plans/'); await btn('Weekly One-Time').click(); await fill({ 'Office price': '645' }); await save('Save', 'Plan saved');
  const q = (await fn(c4, 'customer_plan_quotes', { p_vendor_id: 'b0000000-0000-4000-8000-000000000002', p_meal_type: 'OFFICE', p_lat: 26.855, p_lng: 75.807 })).body.find((x) => x.plan_name === 'Weekly One-Time'); eq(q?.price, 645, 'the app shows the new plan price');
  await btn('Add plan').click(); await fill({ Name: 'Festival', Type: 'trial', Meals: '2', 'Normal price': '70', 'Valid for': '99' }); await dialog().getByRole('button', { name: 'Save' }).click(); await dialog().getByText('A trial is always 1 meal.').waitFor(); await dialog().getByText('This must be 40 or less.').waitFor(); pass++;
  await fill({ Meals: '1', 'Valid for': '1', 'On sale': false }); await save('Save', 'Plan saved'); eq(sql("select is_active from plans where name='Festival'"), 'f', 'a plan can be added off sale');
});
await step('coupons', async () => {
  await go('/coupons/'); await btn('Add coupon').click(); await fill({ Code: 'new-20', Discount: '20' }); await dialog().getByRole('button', { name: 'Save' }).click(); await dialog().getByText('Use 3 to 20 letters and numbers.').waitFor(); await fill({ Code: 'welcome50' }); await dialog().getByRole('button', { name: 'Save' }).click(); await dialog().getByText('This code already exists.').waitFor(); pass++; await fill({ Code: 'new20', 'Smallest order': '100' }); await save('Save', 'Coupon saved');
  eq(sql("select value||':'||min_amount from coupons where code='NEW20'"), '20.00:100.00', 'the coupon is stored in capitals'); await btn('Remove OLD25').click(); await save('Remove coupon', 'Coupon removed'); eq(sql("select count(*) from coupons where code='OLD25'"), 0, 'the coupon is removed');
});
await step('meals', async () => {
  const k = 'b0000000-0000-4000-8000-000000000003', at = { p_vendor_id: k, p_lat: 26.855, p_lng: 75.807 }, row = (n) => page.locator('tbody tr', { hasText: n }), kept = () => sql('select (select count(*) from orders) || \':\' || (select count(*) from subscriptions) || \':\' || (select count(*) from meals_ledger)');
  const app = async () => (await fn(c4, 'customer_meal_categories', at)).body, types = async () => (await app()).map((x) => x.meal_type).join(), before = kept();
  // The first meal the app reads for a kitchen page, exactly as the app asks for it.
  const seen = async () => (await call(c4, `vendor_meals?select=meal_type,title,price,offer_price&vendor_id=eq.${k}&active=eq.true&order=created_at,id`)).body;
  await go('/meals/'); ok(!(await page.locator('nav').getByText(/menu/i).count()), 'the panel has no menu module'); await page.locator('.bar-field select').first().selectOption(k); await page.getByText('1–3 of 3').waitFor(); pass++;
  await btn('Edit Office Thali').click(); await fill({ Name: 'Jaipuri Office', Description: 'Gatte, bajra roti', Price: '120', 'Offer price': '110', Calories: '700' }); await save('Save', 'Meal saved');
  const office = (await app()).find((x) => x.meal_type === 'OFFICE'); eq(`${office.title}|${office.description}|${office.calories}`, 'Jaipuri Office|Gatte, bajra roti|700', 'the app offers the edited meal'); eq((await seen()).find((x) => x.meal_type === 'OFFICE').offer_price, 110, 'and shows its new price');
  await btn('Add meal').click(); await dialog().getByLabel('Kitchen').selectOption(k); await fill({ Name: 'Second Office', Type: 'OFFICE', Price: '90', 'Offer price': '95' }); await dialog().getByRole('button', { name: 'Save' }).click(); await dialog().getByText('This must be lower than the price.').waitFor(); await fill({ 'Offer price': '' }); await dialog().getByRole('button', { name: 'Save' }).click(); await dialog().getByText('already offers “Jaipuri Office”').waitFor(); pass++;
  await fill({ 'On sale': false }); await save('Save', 'Meal saved'); eq((await seen()).length, 3, 'a meal that is off is not shown'); await btn('Put on sale Second Office').click(); await page.locator('.toast', { hasText: 'already offers' }).waitFor(); pass++;
  for (const [n, left] of [['Jaipuri Office', 'STUDENT,HEALTHY'], ['Student Thali', 'HEALTHY'], ['Healthy Thali', '']]) { await btn(`Switch off ${n}`).click(); await save('Switch off', 'can no longer order'); await btn(`Put on sale ${n}`).waitFor(); eq(await types(), left, `after switching off ${n}, the app offers the rest`); }
  await page.getByText('customers cannot order from').waitFor(); await go(`/kitchens/view/?id=${k}`); await page.getByText('None, so nobody can order').waitFor(); pass++;
  await go(`/kitchens/view/?id=${k}&tab=meals`); for (const n of ['Second Office', 'Student Thali', 'Healthy Thali']) { await btn(`Put on sale ${n}`).click(); await row(n).getByText('On sale', { exact: true }).first().waitFor(); } eq(await types(), 'STUDENT,OFFICE,HEALTHY', 'and offers them again'); eq((await app())[1].title, 'Second Office', 'with the meal that replaced the old one');
  eq(kept(), before, 'orders, plans and scheduled meals are unchanged');
});
await step('areas', async () => {
  await go('/areas/'); await btn('Add zone').click(); await fill({ 'Zone name': 'East Jaipur' }); await save('Save', 'Zone saved'); await page.locator('.toast button').first().click(); await btn('Add area').click(); await dialog().getByLabel('Zone').locator('option', { hasText: 'East Jaipur' }).waitFor({ state: 'attached' }); await fill({ 'Area name': 'Raja Park', Zone: { label: 'East Jaipur' }, Pincode: '302004' }); await save('Save', 'Area saved'); eq(sql("select z.name from zone_areas a join zones z on z.id=a.zone_id where area_name='Raja Park'"), 'East Jaipur', 'the area is in its zone');
  await btn('Add price').click(); await fill({ Plan: { label: 'Trial Plan' }, Zone: { label: 'South Jaipur' }, 'Meal type': 'OFFICE', Price: '77' }); await save('Save', 'Price saved'); eq((await fn(c4, 'customer_plan_quotes', { p_vendor_id: 'b0000000-0000-4000-8000-000000000002', p_meal_type: 'OFFICE', p_lat: 26.855, p_lng: 75.807, p_address: 'Malviya Nagar, 302017' })).body.find((x) => x.plan_type === 'trial')?.price, 77, 'the app uses the zone price');
  await btn('Remove Raja Park').click(); await save('Remove', 'Removed'); eq(sql("select count(*) from zone_areas where area_name='Raja Park'"), 0, 'the area is removed');
});
await step('app message', async () => {
  await go('/messages/'); await page.getByLabel('Title').fill('New Year menu'); await page.getByLabel('Message').fill('Try our special thali.'); await btn('Check and send').click(); await dialog().getByText('New Year menu').waitFor(); await btn('Go back').click(); await page.getByText('Not sent. You can still change the message.').waitFor(); eq(sql("select count(*) from notifications where title='New Year menu'"), 0, 'going back sends nothing');
  await btn('Check and send').click(); await dialog().getByRole('button', { name: 'Send message' }).click(); await page.getByText(/Sent to \d+ customers/).waitFor(); ok((await call(c4, 'notifications?select=title&title=eq.New Year menu')).body.length === 1, 'the customer app has the message');
});
await step('settings', async () => {
  await go('/settings/'); await page.getByLabel('Stop taking new orders').check(); await btn('Save settings').click(); await page.getByText('Settings saved').waitFor(); eq(sql("select value::text from system_settings where key='maintenanceMode'"), 'true', 'the setting is stored as before'); eq(lastAudit('SETTINGS_UPDATE'), 1, 'settings changes are logged');
  const args = { p_request_id: crypto.randomUUID(), p_vendor_id: 'b0000000-0000-4000-8000-000000000002', p_plan_id: sql("select id from plans where name='Trial Plan'"), p_meal_type: 'OFFICE', p_slots: ['lunch'], p_start_date: sql('select current_date+2'), p_address_id: 'd0000000-0000-4000-8000-000000000016', p_plan_price: 77, p_expected_total: 77 };
  const c16 = await token('customer16@dev.local'), stopped = await fn(c16, 'customer_place_order', args); ok(stopped.status >= 400, 'the app cannot order while orders are stopped', JSON.stringify(stopped.body));
  await page.getByLabel('Stop taking new orders').uncheck(); await btn('Save settings').click(); await page.waitForTimeout(900); eq(sql("select value::text from system_settings where key='maintenanceMode'"), 'false', 'orders are allowed again');
  const placed = await fn(c16, 'customer_place_order', args); ok(placed.status === 200, 'an order from the app is accepted', JSON.stringify(placed.body)); await go('/orders/'); await page.locator('tbody tr', { hasText: 'Tara Saxena' }).waitFor(); pass++;
});
await step('UPI from the customer to the kitchen', async () => {
  const K1 = 'b0000000-0000-4000-8000-000000000001', id = crypto.randomUUID(), c16 = await token('customer16@dev.local'), plan = sql("select id from plans where name='Trial Plan'");
  const [q] = (await fn(c16, 'customer_plan_quotes', { p_vendor_id: K1, p_meal_type: 'OFFICE', p_lat: 26.855, p_lng: 75.807 })).body.filter((x) => x.plan_type === 'trial');
  const placed = await fn(c16, 'customer_place_order', { p_request_id: id, p_vendor_id: K1, p_plan_id: plan, p_meal_type: 'OFFICE', p_slots: ['lunch'], p_start_date: sql('select current_date+2'), p_address_id: 'd0000000-0000-4000-8000-000000000016', p_plan_price: q.price, p_expected_total: q.price, p_pay_by: 'upi' });
  eq(placed.status, 200, 'an order with UPI is placed');
  await go(`/orders/view/?id=${id}`); await page.getByText('The customer has not paid yet.').waitFor(); pass++;
  // A real picture, sent the way the app sends it.
  const png = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==', 'base64'), path = `${A(46)}/${id}/proof.png`;
  const up = (t, p) => fetch(`${API}/storage/v1/object/payment-proofs/${p}`, { method: 'POST', headers: { authorization: `Bearer ${t}`, 'content-type': 'image/png' }, body: png }), down = async (t) => (await fetch(`${API}/storage/v1/object/authenticated/payment-proofs/${path}`, { headers: t ? { authorization: `Bearer ${t}` } : {} })).status;
  ok(!(await up(c4, path)).ok, 'another customer cannot add a screenshot'); ok((await up(c16, path)).ok, 'the customer adds one'); const send = () => fn(c16, 'customer_submit_payment', { p_order_id: id, p_reference: '512345678901', p_proof_path: path });
  ok((await send()).status < 300, 'and sends the number'); const k1 = await token('kitchen1@dev.local'), k2 = await token('kitchen2@dev.local');
  eq([await down(k1), await down(c16), await down(k2), await down(c4), await down(null)], '200,200,400,400,400', 'only the kitchen and the customer can open the screenshot');
  await go('/'); await page.getByText('UPI payments to check').click(); await page.locator('tbody tr', { hasText: 'Tara Saxena' }).getByRole('button').first().click(); await dialog().getByText('512345678901').waitFor(); await dialog().getByRole('img').waitFor(); ok(await dialog().getByRole('img').evaluate((i) => i.complete && i.naturalWidth > 0), 'the admin sees the screenshot');
  await dialog().getByRole('button', { name: 'Not found' }).click(); await page.locator('dialog[open]').last().locator('textarea').fill('No such payment'); await page.locator('dialog[open]').last().getByRole('button', { name: 'Not found' }).click(); await page.locator('.toast', { hasText: 'The customer was told' }).waitFor();
  const state = async () => (await fn(c16, 'customer_payment', { p_order_id: id })).body; eq((await state()).state + (await state()).reason, 'refusedNo such payment', 'the app shows the reason'); ok((await send()).status < 300, 'the customer sends it again');
  await go(`/orders/view/?id=${id}`); await btn('Check').click(); await dialog().getByRole('button', { name: 'Received' }).click(); await btn('Yes, it arrived').click(); await page.locator('.toast', { hasText: 'Payment confirmed' }).waitFor();
  eq((await state()).state, 'paid', 'the app shows it as paid'); eq(sql(`select payment_status from orders where id='${id}'`), 'PAID', 'and so is the order');
  await go(`/kitchens/view/?id=${K1}&tab=payouts`); await page.getByText('Received from customers by UPI').waitFor(); ok((await page.locator('main').innerText()).includes(`−₹${q.price}`), 'the balance of the kitchen counts it');
  await go(`/kitchens/view/?id=${K1}`); await btn('Change UPI ID').click(); await fill({ 'UPI ID': 'wrong' }); await dialog().getByRole('button', { name: 'Save' }).click(); await dialog().getByText('Enter a valid UPI ID').waitFor(); await fill({ 'UPI ID': 'Annapurna2@ybl' }); await save('Save', 'New payments go to this ID'); eq((await fn(k1, 'kitchen_upi')).body.upi_id, 'annapurna2@ybl', 'the kitchen sees the new UPI ID'); eq(lastAudit('UPI_ID_CHANGED'), 1, 'the change is logged');
  await go('/settings/'); await page.getByLabel('Accept UPI').uncheck(); await btn('Save settings').click(); await page.locator('.toast', { hasText: 'Settings saved' }).waitFor(); eq((await fn(c16, 'customer_booking_rules', { p_vendor_id: K1 })).body.upi, false, 'UPI can be switched off for the app'); await page.locator('.toast button').first().click();
  await page.getByLabel('Accept cash on delivery').uncheck(); await btn('Save settings').click(); await page.getByText('Keep at least one way to pay').waitFor(); pass++; await page.getByLabel('Accept cash on delivery').check(); await page.getByLabel('Accept UPI').check(); await btn('Save settings').click(); await page.locator('.toast', { hasText: 'Settings saved' }).waitFor(); eq((await fn(c16, 'customer_booking_rules', { p_vendor_id: K1 })).body.upi, true, 'and on again');
});
await step('activity', async () => { await go('/activity/?q=refund'); await btn('Refund recorded').click(); await dialog().getByText('Late delivery').waitFor(); pass++; });

// ---------- The database refuses everyone else, whatever the page shows
const outsiders = { visitor: null, customer: c4, kitchen: await token('kitchen1@dev.local'), rider: await token('rider1@dev.local') };
const anyOrder = orderOf(1);
for (const [who, t] of Object.entries(outsiders)) {
  const before = sql("select md5(string_agg(x::text, '' order by x::text)) from (select id, role, status, wallet_balance from profiles) x");
  for (const [name, args] of [['admin_settle_credit', { target_user_id: A(34), settle_amount: 1, payment_mode: 'cash', admin_note: 'x' }], ['admin_grant_and_schedule_credit', { target_user_id: A(34), plan_id: null, meals_qty: 5, start_date: day(1), target_slot: 'lunch', admin_note: 'x' }], ['allocate_user_monthly_credits', { p_user_id: A(34) }], ['admin_plan_meals', { p_subscription_id: anyOrder, p_from: day(1), p_count: 1, p_slots: null, p_extra: true, p_reason: 'xxx' }], ['admin_give_meals', { p_user_id: A(34), p_plan_id: null, p_count: 1, p_from: day(1), p_slot: 'lunch', p_vendor_id: null, p_rider: null, p_reason: 'xxx' }], ['admin_assign_meal', { p_meal_id: anyOrder, p_rider: null }], ['admin_cover_rider', { p_day: day(1), p_from: null, p_to: A(11) }], ['admin_change_address', { p_order_id: anyOrder, p_address_id: anyOrder }], ['admin_message_customer', { p_user_id: A(34), p_title: 'x', p_body: 'x' }], ['admin_set_sign_in_phone', { p_user_id: A(34), p_phone: '9811100009' }], ['admin_close_account', { p_user_id: A(34), p_reason: 'xxx' }], ['admin_hide_review', { p_review_id: anyOrder, p_hidden: true }], ['admin_adjust_wallet', { p_user_id: A(34), p_amount: 500, p_type: 'credit', p_reason: 'x' }], ['admin_create_user', { new_email: 'x@x.in', new_password: 'x'.repeat(9), new_name: 'x', new_role: 'admin' }], ['admin_reset_password', { target_user_id: A('01'), new_password: 'x'.repeat(9) }], ['admin_cancel_order', { p_order_id: anyOrder, p_reason: 'xxx' }], ['kitchen_review_payment', { p_payment_id: anyOrder, p_received: true }], ['admin_record_refund', { p_order_id: anyOrder, p_amount: 1, p_method: 'cash', p_note: 'x' }], ['admin_order_money', { p_order_id: anyOrder }], ['admin_vendor_private', {}], ['admin_send_notification', { p_title: 'x', p_body: 'x' }], ['admin_block_user', { target_user_id: A('01'), reason: 'x' }], ['admin_handle_credit_request', { p_order_id: anyOrder, p_status: 'APPROVED' }], ['admin_settle_pay_later_order', { p_order_id: anyOrder, p_paid_amount: 1, p_payment_mode: 'x' }], ['admin_override_order_assignment', { p_order_id: anyOrder, p_vendor_id: null }]]) ok((await fn(t, name, args)).status >= 400, `${who} is refused ${name}`);
  for (const [path, body] of [[`profiles?id=eq.${A(34)}`, { role: 'admin' }], [`profiles?id=eq.${A(34)}`, { wallet_balance: 9999 }], ['plans?name=eq.Trial Plan', { price: 1 }], ['coupons?code=eq.NEW20', { value: 100 }], ['system_settings?key=eq.codEnabled', { value: false }], [`orders?id=eq.${anyOrder}`, { payment_status: 'PAID', amount: 1 }], ['vendor_payouts?amount=gt.0', { amount: 1 }]]) {
    const r = await call(t, path, { method: 'PATCH', body: JSON.stringify(body), headers: { prefer: 'return=representation' } });
    ok(r.status >= 400 || (Array.isArray(r.body) && !r.body.length), `${who} cannot change ${path.split('?')[0]} (${Object.keys(body)[0]})`, JSON.stringify(r).slice(0, 200));
  }
  for (const table of ['audit_logs', 'support_tickets', 'user_credits', 'vendor_payouts']) { const r = await call(t, `${table}?select=*&limit=50`); const rows = Array.isArray(r.body) ? r.body : []; ok(!rows.length || (table === 'user_credits' && rows.every((x) => x.user_id === A(34))) || (table === 'vendor_payouts' && who === 'kitchen'), `${who} cannot read ${table}`, JSON.stringify(rows).slice(0, 120)); }
  eq(sql("select md5(string_agg(x::text, '' order by x::text)) from (select id, role, status, wallet_balance from profiles) x"), before, `nothing changed after ${who} tried`);
}
await step('lunch and dinner from two kitchens', async () => {
  const K = (n) => `b0000000-0000-4000-8000-00000000000${n}`, day = (n) => sql(`select (now() at time zone 'Asia/Kolkata')::date + ${n}`), c15 = await token('customer15@dev.local');
  // Kitchen 3 moves north. Kitchen 1 does not reach the second address, kitchen 3 does.
  const before = sql(`select id||'|'||coalesce(geo_lat::text,'')||'|'||coalesce(geo_lng::text,'') from vendor_locations where vendor_id='${K(3)}'`).split('\n').map((x) => x.split('|'));
  sql(`update vendor_locations set geo_lat=26.95, geo_lng=75.82 where vendor_id='${K(3)}'`);
  sql(`insert into addresses (id, user_id, type, details, locality, city, pincode, latitude, longitude) values ('d0000000-0000-4000-8000-000000000951','${A(45)}','Home','1 South Street','Gaurav Path','Jaipur','302017',26.857,75.809),('d0000000-0000-4000-8000-000000000952','${A(45)}','Office','2 North Lane','Amer Road','Jaipur','302002',26.96,75.82)`);
  const plan = sql("select id||'|'||price from plans where type::text='weekly' and meals_count=14").split('|');
  const args = (second) => ({ p_request_id: crypto.randomUUID(), p_vendor_id: K(1), p_plan_id: plan[0], p_meal_type: 'STUDENT', p_slots: ['lunch', 'dinner'], p_start_date: day(3), p_address_id: 'd0000000-0000-4000-8000-000000000951', p_plan_price: Number(plan[1]), p_expected_total: Number(plan[1]), p_second: { slot: 'dinner', address_id: 'd0000000-0000-4000-8000-000000000952', vendor_id: second } });
  const price = sql(`select coalesce((select selling_price from vendor_prices where vendor_id='${K(1)}' and plan_id='${plan[0]}' and meal_type='STUDENT'), ${plan[1]})`);
  const a = args(K(3)); a.p_plan_price = a.p_expected_total = Number(price);
  ok((await fn(c15, 'customer_place_order', { ...a, p_second: { ...a.p_second, vendor_id: K(1) } })).body.message === 'SECOND_KITCHEN', 'a kitchen that does not reach the second address is refused');
  const placed = await fn(c15, 'customer_place_order', a); ok(placed.status === 200, 'an order for two kitchens is accepted', JSON.stringify(placed.body));
  const id = sql(`select id from orders where user_id='${A(45)}' order by created_at desc limit 1`), name = (n) => sql(`select name from vendors where id='${K(n)}'`);
  await go('/orders/'); await page.locator('tbody tr', { hasText: `${name(1)} and ${name(3)}` }).waitFor(); pass++;
  await go(`/orders/?kitchen=${K(3)}`); await page.locator('tbody tr', { hasText: `${name(1)} and ${name(3)}` }).waitFor(); pass++;
  await go(`/orders/view/?id=${id}`); const half = (s) => page.locator('.card', { hasText: 'kept apart' }).locator('tbody tr', { hasText: s });
  await half('Lunch').getByText('1 South Street').waitFor(); await half('Dinner').getByText('2 North Lane').waitFor(); await half('Dinner').getByText(name(3)).waitFor(); pass++;
  // Each kitchen reads its own half only.
  const k1 = await token('kitchen1@dev.local'), k3 = await token('kitchen3@dev.local');
  const seen = async (t) => (await call(t, `order_deliveries?select=slot&order_id=eq.${id}`)).body.map((x) => x.slot).join();
  eq(await seen(k1), 'lunch', 'the first kitchen sees lunch only'); eq(await seen(k3), 'dinner', 'the second kitchen sees dinner only');
  // The second kitchen turns it down, so the panel asks for another one.
  const meal = (await call(k3, `meals_ledger?select=id&order_id=eq.${id}&limit=1`)).body[0].id;
  eq((await fn(k3, 'panel_set_meal_status', { p_meal_id: meal, p_status: 'REJECTED', p_reason: 'Too far' })).status, 200, 'the second kitchen can turn it down');
  await go('/'); await page.getByText('orders need a kitchen for lunch or dinner').click(); await page.locator('tbody tr', { hasText: 'Needs a kitchen' }).waitFor(); pass++;
  await go(`/orders/view/?id=${id}`); await half('Dinner').getByText('Needs a kitchen').waitFor(); await btn('Change kitchen or rider for dinner').click();
  await dialog().getByLabel('Kitchen').locator(`option[value="${K(2)}"]`).waitFor({ state: 'attached' }); await fill({ Kitchen: K(2) }); await dialog().getByRole('button', { name: 'Save', exact: true }).click(); await dialog().getByText('does not deliver to the dinner address').waitFor(); pass++;
  await fill({ Kitchen: K(3), Rider: { label: 'Ramesh Kumar' } }); await save('Save', 'The kitchen and rider see it now');
  eq(sql(`select string_agg(distinct vendor_id::text||coalesce(delivery_partner_id::text,'-'), ',') from meals_ledger where order_id='${id}' and _tifbox_slot(slot::text)='dinner'`), K(3) + A(11), 'dinner has its kitchen and rider');
  eq(sql(`select count(*) from meals_ledger where order_id='${id}' and _tifbox_slot(slot::text)='lunch' and vendor_id='${K(1)}'`), 7, 'lunch stays where it was');
  await btn('Change address for dinner').click(); await dialog().getByLabel('Address').locator('option', { hasText: 'South' }).waitFor({ state: 'attached' }); await dialog().getByLabel('Address').selectOption('d0000000-0000-4000-8000-000000000951'); await dialog().getByRole('button', { name: 'Change address' }).click(); await dialog().getByText('Change that kitchen first').waitFor(); pass++; await page.keyboard.press('Escape');
  eq(sql(`select count(*)||' '||max(total_meals)||' '||max(remaining_meals) from subscriptions where order_id='${id}'`), '1 14 14', 'one plan with 14 meals');
  // An ordinary two-meal order: only dinner goes to another kitchen.
  for (const [loc, lat, lng] of before) sql(`update vendor_locations set geo_lat=nullif('${lat}','')::numeric, geo_lng=nullif('${lng}','')::numeric where id='${loc}'`);
  const b = args(K(1)); delete b.p_second; b.p_plan_price = b.p_expected_total = Number(price); b.p_start_date = day(20);
  sql(`update subscriptions set status='expired' where user_id='${A(45)}'`);
  const plain = await fn(c15, 'customer_place_order', b); ok(plain.status === 200, 'an order without a second address works as before', JSON.stringify(plain.body)); const id2 = sql(`select id from orders where user_id='${A(45)}' order by created_at desc limit 1`);
  eq(sql(`select count(*) from order_deliveries where order_id='${id2}'`), 0, 'it keeps one kitchen and address');
  await go(`/orders/view/?id=${id2}`); await btn('Change kitchen or rider').click(); await dialog().getByLabel('For').waitFor(); await dialog().getByLabel('Kitchen').locator(`option[value="${K(3)}"]`).waitFor({ state: 'attached' }); await fill({ For: 'dinner', Kitchen: K(3) }); await save('Save', 'The kitchen and rider see it now'); await half('Dinner').getByText(name(3)).waitFor(); await half('Lunch').getByText(name(1)).waitFor(); pass++;
});
await step('cut-off and delivery days of a kitchen, holidays', async () => {
  const k = 'b0000000-0000-4000-8000-000000000002', rules = async () => (await fn(c4, 'customer_booking_rules', { p_vendor_id: k })).body, lunch = async () => (await rules()).slots.find((s) => s.slot === 'lunch');
  await go(`/kitchens/view/?id=${k}&tab=outlets`); const row = page.locator('tbody tr', { hasText: 'Lunch' }); await row.getByText('As in Settings').waitFor(); await row.getByText('Every day').waitFor(); await row.getByRole('button', { name: 'Edit' }).click();
  await fill({ 'Last time to order': '08:15' }); await dialog().getByLabel('Sun', { exact: true }).uncheck(); await save('Save', 'Hours saved'); await row.getByText('Mon, Tue, Wed, Thu, Fri, Sat').waitFor(); pass++;
  const r = await lunch(); ok(r.cutoff.startsWith('08:15'), 'the app gets the time of this kitchen', r.cutoff); eq(r.days.join(''), '123456', 'and its delivery days');
  await row.getByRole('button', { name: 'Edit' }).click(); await fill({ 'Last time to order': '' }); await dialog().getByLabel('Sun', { exact: true }).check(); await save('Save', 'Hours saved'); eq(sql(`select count(*) from vendor_slots where vendor_id='${k}' and (order_cutoff is not null or days is not null)`), 0, 'emptied again, the settings count');
  const day = sql("select (now() at time zone 'Asia/Kolkata')::date + 9");
  await go('/settings/'); await btn('Add holiday').click(); await fill({ 'First day': day, 'Last day': day, Name: 'Diwali' }); await save('Add holiday', 'Holiday added'); await page.locator('tbody tr', { hasText: 'Diwali' }).getByText('Planned').waitFor(); pass++;
  ok(JSON.stringify((await rules()).closed).includes(day), 'the app does not offer the holiday'); await btn('End').click(); await btn('End holiday').click(); await page.locator('.toast', { hasText: 'Holiday ended' }).waitFor(); ok(!JSON.stringify((await rules()).closed).includes(day), 'and offers the day again');
  eq(sql(`select count(*) from meals_ledger where delivery_date='${day}' and lower(status::text)='scheduled'`) > 0, true, 'meals are back on their day');
});
await step('a session that is no longer admin', async () => {
  await go('/orders/'); sql(`update profiles set status='blocked' where id='${A('01')}'`); await page.reload(); await page.getByText('This admin account is switched off.').waitFor(); pass++; sql(`update profiles set status='active' where id='${A('01')}'`);
  await signIn(page); await page.locator('.shell').waitFor(); await btn('Sign out').click(); await page.getByRole('heading', { name: 'Admin sign in' }).waitFor(); await page.goto(`${BASE}/customers/`); await page.getByRole('heading', { name: 'Admin sign in' }).waitFor(); pass++;
});

const odd = noise.filter((x) => !/status of 40[039]|tifbox\.in/.test(x));
ok(!odd.length, 'no script errors', odd.slice(0, 3).join(' | '));
await browser.close(); server.close();
console.log(`\n${pass} checks passed, ${failed.length} failed`);
process.exit(failed.length ? 1 : 0);
