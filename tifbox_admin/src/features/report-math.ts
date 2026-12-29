import { addDays, dayOf, daysBetween } from '@/lib/format';
import { mealGroup, orderGroup } from '@/lib/status';

export interface OrderRow { id: string; created_at: string; amount: number; wallet_used?: number | null; status: string; payment_status: string; vendor_id: string | null; vendor_price: number | null; plan_id: string | null; meal_type: string | null }
/** Lunch or dinner of an order whose two deliveries are kept apart. */
export interface PartRow { order_id: string; vendor_id: string | null; vendor_price: number | null }
export interface CashRow { amount: number; order_id: string | null; delivery_partner_id: string | null; collected_at: string }
export interface MealRow { id: string; vendor_id: string | null; delivery_partner_id: string | null; delivery_date: string; slot: string; status: string }
const add = (m: Map<string, number>, k: string, n: number) => m.set(k, (m.get(k) ?? 0) + n);
export const kept = (o: { status: string }) => orderGroup(o.status).key !== 'ended';
const sum = (x: { amount: number }[]) => x.reduce((s, r) => s + Number(r.amount), 0);
/** The order's amount is only the part to pay in cash. Wallet money is part of its value too. */
export const worth = (o: { amount: number; wallet_used?: number | null }) => Number(o.amount) + Number(o.wallet_used ?? 0);
const total = (x: OrderRow[]) => x.reduce((s, o) => s + worth(o), 0);

export type Step = 'day' | 'week' | 'month';
/** The first day of the week (Monday) or month a day falls in. */
export function bucket(day: string, step: Step) {
  if (step === 'day') return day;
  if (step === 'month') return `${day.slice(0, 7)}-01`;
  return addDays(day, -((new Date(`${day}T00:00:00Z`).getUTCDay() + 6) % 7));
}
export function buckets(from: string, to: string, step: Step) {
  const out: string[] = [];
  for (let d = from; d <= to; d = addDays(d, 1)) { const b = bucket(d, step); if (out.at(-1) !== b) out.push(b); }
  return out;
}
export function sales(orders: OrderRow[], cash: CashRow[], refunds: { amount: number; created_at: string }[], from: string, to: string, step: Step, upi: { amount: number; created_at: string }[] = []) {
  const good = orders.filter(kept);
  const count = new Map<string, number>(), value = new Map<string, number>(), got = new Map<string, number>(), direct = new Map<string, number>(), back = new Map<string, number>();
  for (const o of good) { const b = bucket(dayOf(o.created_at), step); add(count, b, 1); add(value, b, worth(o)); }
  for (const c of cash) add(got, bucket(dayOf(c.collected_at), step), Number(c.amount));
  for (const p of upi) add(direct, bucket(dayOf(p.created_at), step), Number(p.amount));
  for (const r of refunds) add(back, bucket(dayOf(r.created_at), step), Number(r.amount));
  const rows = buckets(from, to, step).map((d) => ({ day: d, orders: count.get(d) ?? 0, value: value.get(d) ?? 0, cash: got.get(d) ?? 0, upi: direct.get(d) ?? 0, refunds: back.get(d) ?? 0 }));
  return { rows, total: { orders: good.length, value: total(good), cash: sum(cash), upi: sum(upi), refunds: sum(refunds), cancelled: orders.length - good.length, average: good.length ? total(good) / good.length : 0 } };
}
/** An order cooked by two kitchens counts for both, each with half of its value and its own share. */
export function kitchens(all: OrderRow[], meals: MealRow[], payouts: { vendor_id: string; amount: number }[], parts: PartRow[] = [], upi: { vendor_id: string | null; amount: number }[] = []) {
  const split = new Map<string, PartRow[]>();
  for (const p of parts) split.set(p.order_id, [...(split.get(p.order_id) ?? []), p]);
  const orders = all.flatMap((o) => (split.get(o.id) ?? [null]).map((p, _, both) => (p ? { ...o, amount: worth(o) / both.length, wallet_used: 0, vendor_id: p.vendor_id, vendor_price: p.vendor_price } : o)));
  const many = (x: OrderRow[]) => new Set(x.map((o) => o.id)).size;
  const ids = new Set([...orders.map((o) => o.vendor_id), ...meals.map((m) => m.vendor_id), ...payouts.map((p) => p.vendor_id), ...upi.map((p) => p.vendor_id)].filter(Boolean) as string[]);
  return [...ids].map((id) => {
    const mine = orders.filter((o) => o.vendor_id === id), good = mine.filter(kept), m = meals.filter((x) => x.vendor_id === id);
    return { id, orders: many(good), cancelled: many(mine) - many(good), value: total(good), share: good.reduce((s, o) => s + Number(o.vendor_price ?? 0), 0), delivered: m.filter((x) => mealGroup(x.status).key === 'done').length, upi: sum(upi.filter((p) => p.vendor_id === id)), paid: sum(payouts.filter((p) => p.vendor_id === id)) };
  }).sort((a, b) => b.value - a.value);
}
export function riders(meals: MealRow[], cash: CashRow[]) {
  const ids = new Set([...meals.map((m) => m.delivery_partner_id), ...cash.map((c) => c.delivery_partner_id)].filter(Boolean) as string[]);
  return [...ids].map((id) => {
    const m = meals.filter((x) => x.delivery_partner_id === id);
    const n = (k: string) => m.filter((x) => mealGroup(x.status).key === k).length;
    return { id, given: m.length, delivered: n('done'), cancelled: n('ended'), cash: sum(cash.filter((c) => c.delivery_partner_id === id)) };
  }).sort((a, b) => b.delivered - a.delivered);
}
export const span = (from: string, to: string) => daysBetween(from, to) + 1;
