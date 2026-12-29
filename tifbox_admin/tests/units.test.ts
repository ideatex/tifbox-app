import { describe, expect, it } from 'vitest';
import { cell, toCsv } from '../src/lib/csv';
import { clean, explain, idRange } from '../src/lib/db';
import { addDays, cleanPhone, dayOf, daysBetween, money } from '../src/lib/format';
import { cashDue } from '../src/features/shared';
import { worth } from '../src/features/report-math';
import { phoneText } from '../src/lib/db';
import { MEAL, ORDER, mealGroup, mealType, mealTypeName, nextSteps, offered, orderGroup, slotName } from '../src/lib/status';
import { holdState } from '../src/features/holds';
import { problem, tidy } from '../src/ui/form';
import { nice } from '../src/ui/chart';
import { bucket, buckets, kitchens, sales } from '../src/features/report-math';

describe('dates are Indian dates', () => {
  it('late evening UTC is the next day in India', () => { expect(dayOf('2026-12-27T19:00:00Z')).toBe('2026-12-28'); expect(dayOf('2026-12-27T18:00:00Z')).toBe('2026-12-27'); });
  it('adds and counts across months', () => { expect(addDays('2026-12-30', 5)).toBe('2027-01-04'); expect(daysBetween('2028-02-28', '2028-03-01')).toBe(2); });
});
it('formats money the Indian way', () => { expect(money(123456.5)).toBe('₹1,23,456.5'); expect(money(-20)).toBe('−₹20'); expect(money(null)).toBe('₹0'); });
it('cleans phone numbers', () => { expect(cleanPhone('+91 98111 22233')).toBe('9811122233'); expect(cleanPhone('09811122233')).toBe('9811122233'); expect(cleanPhone('9198111222')).toBe('9198111222'); expect(cleanPhone('12345')).toBeNull(); });
it('searches cannot break out of a filter', () => { expect(clean('a,b)(c%*"\\')).toBe('a b c'); });
it('finds orders by the start of the number', () => { expect(idRange('#12AB')).toEqual(['12ab0000-0000-0000-0000-000000000000', '12abffff-ffff-ffff-ffff-ffffffffffff']); expect(idRange('rohan')).toBeNull(); expect(idRange('12ab34cd99')).toBeNull(); });
it('exports are safe to open in a spreadsheet', () => { expect(cell('=HYPERLINK("x")')).toBe('"\'=HYPERLINK(""x"")"'); expect(cell(-5)).toBe('-5'); expect(toCsv(['a'], [['x,y'], [null]])).toBe('a\r\n"x,y"\r\n'); });
it('explains errors without technical words', () => { expect(explain({ code: 'PGRST202' }).kind).toBe('update'); expect(explain({ code: '42501', message: 'permission denied for table x' }).message).toBe('Your account is not allowed to do this.'); expect(explain({ code: 'P0001', message: 'Order not found.' }).message).toBe('Order not found.'); });
it('knows every spelling of a status once', () => { for (const g of [MEAL, ORDER]) { const all = g.flatMap((x) => x.values); expect(new Set(all).size).toBe(all.length); } expect(mealGroup('ready_to_deliver').key).toBe('packed'); expect(orderGroup('Order Picked Up').key).toBe('way'); expect(nextSteps('DELIVERED').map((x) => x.value)).toEqual(['RETURNED']); expect(nextSteps('RETURNED')).toEqual([]); expect(nextSteps('held')).toEqual([]); });
it('checks and tidies forms', () => {
  const f = { name: 'x', label: 'Amount', type: 'money' as const, required: true, min: 1 };
  expect(problem(f, {})).toBe('Enter amount.'); expect(problem(f, { x: 'abc' })).toBe('Enter a number.'); expect(problem(f, { x: '0' })).toBe('This must be 1 or more.'); expect(problem(f, { x: '5' })).toBeNull();
  expect(tidy([f, { name: 'n', label: 'N' }, { name: 'h', label: 'H', show: () => false }], { x: '5.50', n: '  ', h: 'y' })).toEqual({ x: 5.5, n: null });
});
describe('reports', () => {
  const o = (amount: number, status: string, created_at: string) => ({ id: 'x', amount, status, created_at, payment_status: 'PAID', vendor_id: 'v', vendor_price: amount * 0.75, plan_id: null, meal_type: null });
  it('leaves out cancelled orders and groups by Indian day', () => {
    const s = sales([o(100, 'ACCEPTED', '2026-12-27T19:00:00Z'), o(50, 'cancelled', '2026-12-28T05:00:00Z')], [{ amount: 40, order_id: null, delivery_partner_id: null, collected_at: '2026-12-28T05:00:00Z' }], [], '2026-12-27', '2026-12-28', 'day', [{ amount: 60, created_at: '2026-12-27T19:00:00Z' }]);
    expect(s.rows).toEqual([{ day: '2026-12-27', orders: 0, value: 0, cash: 0, upi: 0, refunds: 0 }, { day: '2026-12-28', orders: 1, value: 100, cash: 40, upi: 60, refunds: 0 }]); expect(s.total.cancelled).toBe(1);
  });
  it('weeks start on Monday', () => { expect(bucket('2026-12-27', 'week')).toBe('2026-12-21'); expect(bucket('2026-12-28', 'week')).toBe('2026-12-28'); expect(buckets('2026-11-30', '2027-01-01', 'month')).toEqual(['2026-11-01', '2026-12-01', '2027-01-01']); });
  it('adds up each kitchen', () => { expect(kitchens([o(100, 'ACCEPTED', '2026-12-28T05:00:00Z')], [], [{ vendor_id: 'v', amount: 30 }], [], [{ vendor_id: 'v', amount: 100 }])[0]).toMatchObject({ orders: 1, value: 100, share: 75, upi: 100, paid: 30 }); });
  it('shares an order between its two kitchens', () => {
    const order = { ...o(100, 'ACCEPTED', '2026-12-28T05:00:00Z'), id: 'two' }, part = (vendor_id: string | null, vendor_price: number) => ({ order_id: 'two', vendor_id, vendor_price });
    const both = kitchens([order], [], [], [part('v', 40), part('w', 30)]);
    expect(both.find((k) => k.id === 'v')).toMatchObject({ orders: 1, value: 50, share: 40 }); expect(both.find((k) => k.id === 'w')).toMatchObject({ orders: 1, value: 50, share: 30 });
    expect(kitchens([order], [], [], [part('v', 40), part('v', 35)])).toMatchObject([{ id: 'v', orders: 1, value: 100, share: 75 }]);
    expect(kitchens([order], [], [], [part('v', 40), part(null, 30)])).toMatchObject([{ id: 'v', orders: 1, value: 50, share: 40 }]);
  });
});
it('rounds the chart axis up', () => { expect(nice(4600)).toBe(5000); expect(nice(0)).toBe(1); expect(nice(1)).toBe(1); });
it('shows what a rider has to collect', () => {
  const bill = { amount: 599, payment_status: 'PENDING', payment_method: 'cod' }, due = (m: object) => cashDue({ status: 'scheduled', pending_amount: 0, order: bill, ...m });
  expect(due({})).toBe(599); expect(due({ pending_amount: 200 })).toBe(200); expect(due({ status: 'CANCELLED' })).toBe(0);
  expect(due({ order: { ...bill, payment_status: 'PAID' }, pending_amount: 599 })).toBe(0); expect(due({ order: { ...bill, payment_status: 'PAY_LATER' } })).toBe(0); expect(due({ order: { ...bill, payment_status: 'PARTIAL' }, pending_amount: 99 })).toBe(99);
});
it('searches phone numbers however they are typed', () => {
  expect(phoneText('98000 00104')).toBe('9800000104'); expect(phoneText('+91 98000-00104')).toBe('9800000104'); expect(phoneText('9800')).toBe('9800'); expect(phoneText('Asha 12')).toBe('Asha 12');
});
it('counts wallet money in the value of an order', () => { expect(worth({ amount: 499, wallet_used: 100 })).toBe(599); expect(worth({ amount: 499, wallet_used: null })).toBe(499); });
it('reads older spellings of a meal type like the app does', () => { expect(mealType('student thali')).toBe('STUDENT'); expect(mealTypeName('OFFICE')).toBe('Office'); expect(mealType('snack')).toBeNull(); expect(mealTypeName(null)).toBe('–'); });
it('offers lunch and dinner only, and still names old breakfasts', () => {
  expect(offered(null)).toEqual(['Lunch', 'Dinner']); expect(offered(['Breakfast', 'dinner'])).toEqual(['Dinner']); expect(offered(['Breakfast'])).toEqual([]); expect(slotName('breakfast')).toBe('Breakfast');
});
it('says where a kitchen hold stands', () => {
  const h = (start_date: string, end_date: string) => holdState({ start_date, end_date, resumed_at: null }, '2026-12-28');
  expect(h('2026-12-27', '2026-12-28')).toBe('On hold now'); expect(h('2026-12-29', '2026-12-30')).toBe('Planned'); expect(h('2026-12-20', '2026-12-27')).toBe('Over'); expect(h('2026-12-30', '2026-12-29')).toBe('Taken back');
});
it('puts the codes of the database checks in words', () => { expect(explain({ code: 'P0001', message: 'PHONE_IN_USE' }).message).toBe('This phone number is already used by another account.'); expect(explain({ code: 'P0001', message: 'KITCHEN_ON_HOLD' }).message).toMatch(/not cooking/); });
