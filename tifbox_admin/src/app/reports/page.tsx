'use client';
import { useQuery } from '@tanstack/react-query';
import { Download, Printer } from 'lucide-react';
import type { ReactNode } from 'react';
import { db, get, readAll } from '@/lib/db';
import { download } from '@/lib/csv';
import { addDays, date, dayEnd, dayStart, money, num, plural, today, weekday } from '@/lib/format';
import { MEAL_TYPES, mealGroup, orderGroup, slotName } from '@/lib/status';
import { usePlans } from '@/features/shared';
import { kitchens, riders, sales, span, type CashRow, type MealRow, type OrderRow, type PartRow, type Step } from '@/features/report-math';
import { Button, Card, Empty, Load, Note, PageHead, Tabs } from '@/ui/controls';
import { BarChart } from '@/ui/chart';
import { Table, useParams2, type Column } from '@/ui/list';

type Tab = 'sales' | 'kitchens' | 'riders' | 'plans' | 'cooking';
const TABS: { key: Tab; label: string }[] = [{ key: 'sales', label: 'Sales' }, { key: 'kitchens', label: 'Kitchens' }, { key: 'riders', label: 'Riders and cash' }, { key: 'plans', label: 'Plans' }, { key: 'cooking', label: 'Cooking list' }];
const useNames = () => useQuery({ queryKey: ['names'], staleTime: 60_000, queryFn: async () => {
  const [v, r] = await Promise.all([get<{ id: string; name: string }[]>(db.from('vendors').select('id, name')), get<{ id: string; full_name: string }[]>(db.from('profiles').select('id, full_name').eq('role', 'delivery'))]);
  return new Map([...v.map((x) => [x.id, x.name] as const), ...r.map((x) => [x.id, x.full_name] as const)]);
} });
const Figures = ({ items }: { items: [string, string, string?][] }) => <div className="figures">{items.map(([k, v, s]) => <div key={k} className="figure"><span>{k}</span><strong>{v}</strong>{s && <small>{s}</small>}</div>)}</div>;
function Sheet<T>({ title, file, rows, columns, rowKey, href, empty, foot }: { title: string; file: string; rows: T[]; columns: Column<T>[]; rowKey: (r: T) => string; href?: (r: T) => string; empty: string; foot?: ReactNode }) {
  const cols = columns.filter((c) => c.csv);
  return <Card title={title} flush action={rows.length > 0 && <Button small icon={Download} onClick={() => download(`tifbox-${file}`, cols.map((c) => c.label), rows.map((r) => cols.map((c) => c.csv!(r))))}>Export</Button>}>{rows.length ? <Table rows={rows} columns={columns} rowKey={rowKey} href={href} foot={foot} /> : <Empty title={empty} />}</Card>;
}
const Cut = ({ on }: { on: boolean }) => (on ? <Note tone="warn">There are too many records to add up at once, so these numbers are not complete. Choose a shorter period.</Note> : null);

export default function Reports() {
  const { get: param, set } = useParams2();
  const now = today();
  const tab = TABS.find((t) => t.key === param('tab'))?.key ?? 'sales';
  const to = param('to') || now, from = param('from') || addDays(now, -29);
  const bad = from > to ? 'The first day is after the last day.' : span(from, to) > 400 ? 'Choose at most 400 days.' : '';
  const quick = (days: number) => set({ from: addDays(now, -(days - 1)), to: null });
  return (
    <>
      <PageHead title="Reports"><Button icon={Printer} onClick={() => window.print()}>Print</Button></PageHead>
      <Tabs<Tab> label="Report" items={TABS} value={tab} onChange={(t) => set({ tab: t === 'sales' ? null : t })} />
      {tab === 'sales' || tab === 'kitchens' || tab === 'riders' ? <>
        <div className="card card-flush" style={{ marginBottom: 18 }}><div className="bar" style={{ border: 0 }}>
          <label className="bar-field"><span>From</span><input type="date" value={from} max={to} onChange={(e) => set({ from: e.target.value || null })} /></label><label className="bar-field"><span>Until</span><input type="date" value={to} onChange={(e) => set({ to: e.target.value || null })} /></label>
          <div className="page-actions"><Button small onClick={() => quick(7)}>7 days</Button><Button small onClick={() => quick(30)}>30 days</Button><Button small onClick={() => quick(90)}>90 days</Button></div>
        </div></div>
        {bad ? <Note tone="warn">{bad}</Note> : tab === 'sales' ? <Sales from={from} to={to} /> : tab === 'kitchens' ? <Kitchens from={from} to={to} /> : <Riders from={from} to={to} />}
      </> : tab === 'plans' ? <PlansReport /> : <Cooking />}
    </>
  );
}
interface Range { from: string; to: string }
const readOrders = ({ from, to }: Range) => readAll<OrderRow>((a, b) => db.from('order_shares').select('id, created_at, amount, wallet_used, status, payment_status, vendor_id, vendor_price, plan_id, meal_type').gte('created_at', dayStart(from)).lte('created_at', dayEnd(to)).order('id').range(a, b));
const readParts = ({ from, to }: Range) => readAll<PartRow>((a, b) => db.from('delivery_shares').select('order_id, vendor_id, vendor_price, order:orders!order_id!inner(created_at)').gte('order.created_at', dayStart(from)).lte('order.created_at', dayEnd(to)).order('order_id').order('slot').range(a, b));
const readCash = ({ from, to }: Range) => readAll<CashRow>((a, b) => db.from('cash_collections').select('amount, order_id, delivery_partner_id, collected_at').gte('collected_at', dayStart(from)).lte('collected_at', dayEnd(to)).order('id').range(a, b));
const readUpi = ({ from, to }: Range) => readAll<{ vendor_id: string | null; amount: number; created_at: string }>((a, b) => db.from('payments').select('vendor_id, amount, created_at').eq('status', 'captured').gte('created_at', dayStart(from)).lte('created_at', dayEnd(to)).order('id').range(a, b));
const readMeals = ({ from, to }: Range) => readAll<MealRow>((a, b) => db.from('meals_ledger').select('id, vendor_id, delivery_partner_id, delivery_date, slot, status').gte('delivery_date', from).lte('delivery_date', to).order('id').range(a, b));

function Sales(r: Range) {
  const { get: param, set } = useParams2();
  const step = (['week', 'month'].includes(param('by')) ? param('by') : span(r.from, r.to) > 62 ? 'week' : 'day') as Step;
  const q = useQuery({ queryKey: ['report-sales', r.from, r.to], queryFn: async () => {
    const [orders, cash, upi, refunds, due] = await Promise.all([readOrders(r), readCash(r), readUpi(r),
      readAll<{ amount: number; created_at: string }>((a, b) => db.from('payments').select('amount, created_at').eq('status', 'refunded').gte('created_at', dayStart(r.from)).lte('created_at', dayEnd(r.to)).order('id').range(a, b)),
      readAll<{ id: string; amount: number; status: string; cash: { amount: number }[] }>((a, b) => db.from('orders').select('id, amount, status, cash:cash_collections!order_id(amount)').in('payment_status', ['PENDING', 'PARTIAL']).or('order_type.is.null,order_type.eq.NORMAL').order('id').range(a, b))]);
    const pending = due.rows.filter((o) => orderGroup(o.status).key !== 'ended').reduce((s, o) => s + Math.max(0, Number(o.amount) - o.cash.reduce((x, c) => x + Number(c.amount), 0)), 0);
    return { orders, cash, upi, refunds, pending, cut: due.cut || upi.cut };
  } });
  return <Load q={q} rows={8}>{(d) => {
    const s = sales(d.orders.rows, d.cash.rows, d.refunds.rows, r.from, r.to, step, d.upi.rows);
    const name = (x: string) => (step === 'day' ? weekday(x) : step === 'week' ? `Week of ${date(x)}` : date(x).replace(/^\d+ /, ''));
    return (
      <div className="stack">
        <Cut on={d.orders.cut || d.cash.cut || d.refunds.cut || d.cut} />
        <Figures items={[['Order value', money(s.total.value), `${plural(s.total.orders, 'order')}, ${num(s.total.cancelled)} cancelled`], ['Average order', money(Math.round(s.total.average))], ['Cash collected', money(s.total.cash)], ['Received by UPI', money(s.total.upi), 'Paid straight to the kitchens'], ['Refunded', money(s.total.refunds)], ['Still to collect', money(d.pending), 'From all orders, not only this period']]} />
        <Card title="Order value" action={<div className="page-actions" role="group" aria-label="Group by">{(['day', 'week', 'month'] as Step[]).map((x) => <Button key={x} small look={x === step ? 'primary' : 'plain'} aria-pressed={x === step} onClick={() => set({ by: x })}>{x === 'day' ? 'Daily' : x === 'week' ? 'Weekly' : 'Monthly'}</Button>)}</div>}><BarChart bars={s.rows.map((x) => ({ label: name(x.day), short: date(x.day), value: x.value }))} format={money} title="Order value by period" /></Card>
        <Sheet title="Numbers" file={`sales-${r.from}-${r.to}`} rows={[...s.rows].reverse()} rowKey={(x) => x.day} empty="No sales" columns={[{ key: 'd', label: 'Period', cell: (x) => name(x.day), csv: (x) => x.day }, { key: 'o', label: 'Orders', right: true, cell: (x) => x.orders, csv: (x) => x.orders }, { key: 'v', label: 'Order value', right: true, cell: (x) => money(x.value), csv: (x) => x.value }, { key: 'c', label: 'Cash collected', right: true, cell: (x) => money(x.cash), csv: (x) => x.cash }, { key: 'u', label: 'By UPI', right: true, cell: (x) => money(x.upi), csv: (x) => x.upi }, { key: 'r', label: 'Refunded', right: true, cell: (x) => money(x.refunds), csv: (x) => x.refunds }]} />
      </div>
    );
  }}</Load>;
}
function Kitchens(r: Range) {
  const names = useNames().data;
  const q = useQuery({ queryKey: ['report-kitchens', r.from, r.to], queryFn: async () => { const [orders, meals, parts, upi, payouts] = await Promise.all([readOrders(r), readMeals(r), readParts(r), readUpi(r), readAll<{ vendor_id: string; amount: number }>((a, b) => db.from('vendor_payouts').select('vendor_id, amount').gte('payment_date', r.from).lte('payment_date', r.to).order('id').range(a, b))]); return { orders, meals, parts, upi, payouts }; } });
  return <Load q={q} rows={8}>{(d) => { const rows = kitchens(d.orders.rows, d.meals.rows, d.payouts.rows, d.parts.rows, d.upi.rows); const n = (id: string) => names?.get(id) ?? 'Removed kitchen'; return (
    <div className="stack"><Cut on={d.orders.cut || d.meals.cut || d.parts.cut || d.upi.cut || d.payouts.cut} />
      <Sheet title="Kitchens" file={`kitchens-${r.from}-${r.to}`} rows={rows} rowKey={(x) => x.id} href={(x) => `/kitchens/view/?id=${x.id}`} empty="No orders in this period" columns={[{ key: 'n', label: 'Kitchen', cell: (x) => n(x.id), csv: (x) => n(x.id) }, { key: 'o', label: 'Orders', right: true, cell: (x) => x.orders, csv: (x) => x.orders }, { key: 'c', label: 'Cancelled', right: true, cell: (x) => x.cancelled, csv: (x) => x.cancelled }, { key: 'm', label: 'Meals delivered', right: true, cell: (x) => x.delivered, csv: (x) => x.delivered }, { key: 'v', label: 'Order value', right: true, cell: (x) => money(x.value), csv: (x) => x.value }, { key: 's', label: "Kitchen's share", right: true, cell: (x) => money(x.share), csv: (x) => x.share }, { key: 'u', label: 'Received by UPI', right: true, cell: (x) => money(x.upi), csv: (x) => x.upi }, { key: 'p', label: 'Paid out', right: true, cell: (x) => money(x.paid), csv: (x) => x.paid }]} />
      <p className="muted">The kitchen&apos;s share comes from the price agreed on each order. It counts orders placed in this period, even when meals are still to be delivered. An order with lunch and dinner from two kitchens counts for both, each with half of its value. UPI payments go straight to the kitchen; what is still to pay is on the kitchen&apos;s page, under Payouts.</p>
    </div>); }}</Load>;
}
function Riders(r: Range) {
  const names = useNames().data;
  const q = useQuery({ queryKey: ['report-riders', r.from, r.to], queryFn: async () => { const [meals, cash] = await Promise.all([readMeals(r), readCash(r)]); return { meals, cash }; } });
  return <Load q={q} rows={8}>{(d) => { const rows = riders(d.meals.rows, d.cash.rows); const n = (id: string) => names?.get(id) ?? 'Removed rider'; return (
    <div className="stack"><Cut on={d.meals.cut || d.cash.cut} />
      <Sheet title="Riders" file={`riders-${r.from}-${r.to}`} rows={rows} rowKey={(x) => x.id} href={(x) => `/riders/view/?id=${x.id}`} empty="No deliveries in this period" columns={[{ key: 'n', label: 'Rider', cell: (x) => n(x.id), csv: (x) => n(x.id) }, { key: 'g', label: 'Meals given', right: true, cell: (x) => x.given, csv: (x) => x.given }, { key: 'd', label: 'Delivered', right: true, cell: (x) => x.delivered, csv: (x) => x.delivered }, { key: 'c', label: 'Cancelled', right: true, cell: (x) => x.cancelled, csv: (x) => x.cancelled }, { key: 'a', label: 'Cash collected', right: true, cell: (x) => money(x.cash), csv: (x) => x.cash }]} />
    </div>); }}</Load>;
}
function PlansReport() {
  const plans = usePlans();
  const q = useQuery({ queryKey: ['report-plans'], queryFn: () => readAll<{ id: string; plan_id: string | null; expiry_date: string; total_meals: number; remaining_meals: number }>((a, b) => db.from('subscriptions').select('id, plan_id, expiry_date, total_meals, remaining_meals').in('status', ['active', 'paused']).gte('expiry_date', dayStart(today())).order('id').range(a, b)) });
  return <Load q={q}>{({ rows, cut }) => {
    const soon = new Date(dayEnd(addDays(today(), 7)));
    const by = [...new Set(rows.map((s) => s.plan_id ?? ''))].map((id) => { const m = rows.filter((s) => (s.plan_id ?? '') === id); const total = m.reduce((s, x) => s + x.total_meals, 0), left = m.reduce((s, x) => s + x.remaining_meals, 0); return { id, name: plans.find((p) => p.value === id)?.label ?? 'Removed plan', running: m.length, used: total - left, total, ending: m.filter((x) => new Date(x.expiry_date) <= soon).length }; }).sort((a, b) => b.running - a.running);
    const used = by.reduce((s, x) => s + x.used, 0), total = by.reduce((s, x) => s + x.total, 0);
    return <div className="stack"><Cut on={cut} /><Figures items={[['Running plans', num(rows.length)], ['Meals used', `${total ? Math.round((used / total) * 100) : 0}%`, `${num(used)} of ${num(total)}`], ['End within 7 days', num(by.reduce((s, x) => s + x.ending, 0))]]} />
      <Sheet title="By plan" file={`plans-${today()}`} rows={by} rowKey={(x) => x.id} empty="No running plans" href={(x) => `/subscriptions/?plan=${x.id}`} columns={[{ key: 'n', label: 'Plan', cell: (x) => x.name, csv: (x) => x.name }, { key: 'r', label: 'Running', right: true, cell: (x) => x.running, csv: (x) => x.running }, { key: 'u', label: 'Meals used', right: true, cell: (x) => `${num(x.used)} of ${num(x.total)}`, csv: (x) => x.used }, { key: 'e', label: 'End within 7 days', right: true, cell: (x) => x.ending, csv: (x) => x.ending }]} /></div>;
  }}</Load>;
}
function Cooking() {
  const { get: param, set } = useParams2();
  const day = param('day') || today();
  const names = useNames().data;
  const q = useQuery({ queryKey: ['report-cooking', day], queryFn: () => readAll<{ vendor_id: string | null; slot: string; status: string; order: { meal_type: string | null; quantity: number | null } | null }>((a, b) => db.from('meals_ledger').select('vendor_id, slot, status, order:orders!order_id(meal_type, quantity)').eq('delivery_date', day).order('id').range(a, b)) });
  return <div className="stack">
    <div className="card card-flush"><div className="bar" style={{ border: 0 }}><label className="bar-field"><span>Day</span><input type="date" value={day} onChange={(e) => set({ day: e.target.value || null })} /></label><div className="page-actions"><Button small onClick={() => set({ day: null })}>Today</Button><Button small onClick={() => set({ day: addDays(today(), 1) })}>Tomorrow</Button></div></div></div>
    <Load q={q}>{({ rows, cut }) => {
      const live = rows.filter((m) => !['ended', 'held'].includes(mealGroup(m.status).key));
      const map = new Map<string, { key: string; kitchen: string; slot: string; total: number; [k: string]: string | number }>();
      for (const m of live) { const kitchen = names?.get(m.vendor_id ?? '') ?? 'No kitchen', slot = slotName(m.slot), key = `${kitchen}|${slot}`, t = m.order?.meal_type ?? 'OTHER', n = m.order?.quantity ?? 1; const r = map.get(key) ?? { key, kitchen, slot, total: 0 }; r[t] = Number(r[t] ?? 0) + n; r.total += n; map.set(key, r); }
      const list = [...map.values()].sort((a, b) => a.kitchen.localeCompare(b.kitchen) || b.slot.localeCompare(a.slot));
      return <><Cut on={cut} /><Sheet title={`To cook on ${weekday(day)}`} file={`cooking-${day}`} rows={list} rowKey={(r) => r.key} empty="No meals on this day" columns={[{ key: 'k', label: 'Kitchen', cell: (r) => r.kitchen, csv: (r) => r.kitchen }, { key: 's', label: 'Meal', cell: (r) => r.slot, csv: (r) => r.slot }, ...MEAL_TYPES.map((t) => ({ key: t.value, label: t.label, right: true, cell: (r: (typeof list)[number]) => r[t.value] ?? 0, csv: (r: (typeof list)[number]) => Number(r[t.value] ?? 0) })), { key: 't', label: 'Total', right: true, cell: (r) => <b>{r.total}</b>, csv: (r) => r.total }]} /></>;
    }}</Load>
  </div>;
}
