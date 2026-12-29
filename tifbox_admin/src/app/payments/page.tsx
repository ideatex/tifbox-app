'use client';
import { db } from '@/lib/db';
import { date, dateTime, dayEnd, dayStart, money, phone, ref } from '@/lib/format';
import { PAYMENT, ORDER } from '@/lib/status';
import { OrderStatus, PayStatus, ownerFilter, payMethod, useRiders, type Named, type Person } from '@/features/shared';
import { UpiToCheck } from '@/features/upi';
import { Badge, PageHead, Tabs } from '@/ui/controls';
import { List, Two, useParams2, type Column } from '@/ui/list';

interface Cash { id: string; order_id: string | null; amount: number; pending_amount_after: number | null; payment_method: string | null; reference_id: string | null; collected_at: string; rider: Person | null; kitchen: Named | null; order: { person: Person | null } | null }
interface Due { id: string; amount: number; status: string; payment_status: string; created_at: string; start_date: string | null; person: Person | null; kitchen: Named | null; rider: Person | null }
interface Pay { id: string; order_id: string | null; amount: number; status: string | null; method: string | null; note: string | null; reference: string | null; created_at: string; person: Person | null; order: { payment_status: string } | null }
const CASH: Column<Cash>[] = [
  { key: 'o', label: 'Order', cell: (c) => <Two a={ref(c.order_id)} b={c.order?.person?.full_name} />, csv: (c) => ref(c.order_id) },
  { key: 't', label: 'Collected', cell: (c) => dateTime(c.collected_at), csv: (c) => c.collected_at, sort: 'collected_at' },
  { key: 'r', label: 'Rider', cell: (c) => c.rider?.full_name ?? '–', csv: (c) => c.rider?.full_name }, { key: 'k', label: 'Kitchen', cell: (c) => c.kitchen?.name ?? '–', csv: (c) => c.kitchen?.name },
  { key: 'm', label: 'Method', cell: (c) => <Two a={payMethod(c.payment_method)} b={c.reference_id} />, csv: (c) => c.payment_method },
  { key: 'l', label: 'Left to pay', right: true, cell: (c) => money(c.pending_amount_after), csv: (c) => Number(c.pending_amount_after ?? 0) }, { key: 'a', label: 'Amount', right: true, cell: (c) => <b>{money(c.amount)}</b>, csv: (c) => Number(c.amount), sort: 'amount' },
];
const DUE: Column<Due>[] = [
  { key: 'o', label: 'Order', cell: (o) => <Two a={ref(o.id)} b={dateTime(o.created_at)} />, csv: (o) => ref(o.id), sort: 'created_at' }, { key: 'c', label: 'Customer', cell: (o) => <Two a={o.person?.full_name ?? 'Removed account'} b={phone(o.person?.phone)} />, csv: (o) => o.person?.full_name },
  { key: 's', label: 'Starts', cell: (o) => date(o.start_date), csv: (o) => o.start_date, sort: 'start_date' }, { key: 'k', label: 'Kitchen', cell: (o) => o.kitchen?.name ?? '–', csv: (o) => o.kitchen?.name }, { key: 'r', label: 'Rider', cell: (o) => o.rider?.full_name ?? 'None yet', csv: (o) => o.rider?.full_name },
  { key: 'st', label: 'Order status', cell: (o) => <OrderStatus value={o.status} /> }, { key: 'p', label: 'Payment', cell: (o) => <PayStatus value={o.payment_status} />, csv: (o) => PAYMENT[o.payment_status]?.label }, { key: 'a', label: 'Order total', right: true, cell: (o) => money(o.amount), csv: (o) => Number(o.amount), sort: 'amount' },
];
const payWord = (p: Pay) => ({ refunded: 'Refunded', failed: 'Not found', captured: 'Received', submitted: 'To check' } as Record<string, string>)[p.status ?? ''] ?? '–';
const PAY: Column<Pay>[] = [
  { key: 'o', label: 'Order', cell: (p) => <Two a={ref(p.order_id)} b={p.person?.full_name} />, csv: (p) => ref(p.order_id) }, { key: 't', label: 'When', cell: (p) => dateTime(p.created_at), csv: (p) => p.created_at, sort: 'created_at' }, { key: 'm', label: 'Method', cell: (p) => <Two a={payMethod(p.method)} b={p.reference} />, csv: (p) => p.method },
  { key: 'n', label: 'Note', cell: (p) => p.note ?? '–', csv: (p) => p.note }, { key: 's', label: 'Record', cell: (p) => <Badge tone={p.status === 'refunded' ? 'info' : p.status === 'failed' ? 'bad' : payWord(p) === 'Received' ? 'good' : 'neutral'}>{payWord(p)}</Badge>, csv: payWord }, { key: 'a', label: 'Amount', right: true, cell: (p) => money(p.amount), csv: (p) => Number(p.amount), sort: 'amount' },
];
type Tab = 'cash' | 'due' | 'upi' | 'records';
export default function Payments() {
  const { get, set } = useParams2();
  const riders = useRiders();
  const tab = (['due', 'upi', 'records'].includes(get('tab')) ? get('tab') : 'cash') as Tab;
  const dates = [{ key: 'from', label: 'From', type: 'date' as const }, { key: 'to', label: 'Until', type: 'date' as const }];
  return (
    <>
      <PageHead title="Payments" sub="An order counts as paid only when a rider records the cash, or when the kitchen or you confirm the UPI payment." />
      <Tabs<Tab> label="Payment records" value={tab} onChange={(t) => set({ tab: t === 'cash' ? null : t, q: null, page: null, sort: null, dir: null, from: null, to: null, rider: null, kind: null })} items={[{ key: 'cash', label: 'Cash collected' }, { key: 'due', label: 'Still to collect' }, { key: 'upi', label: 'UPI to check' }, { key: 'records', label: 'UPI and refunds' }]} />
      {tab === 'cash' && <List<Cash> key="cash" name="cash" columns={CASH} sort="collected_at" search="Order number" file="cash-collected" rowKey={(c) => c.id} href={(c) => `/orders/view/?id=${c.order_id}`} empty="No cash recorded yet" filters={[{ key: 'rider', label: 'Rider', options: riders }, ...dates]}
        load={async ({ search, filters: f, sort, up, from, to }) => {
          let q = db.from('cash_collections').select('id, order_id, amount, pending_amount_after, payment_method, reference_id, collected_at, rider:profiles!delivery_partner_id(full_name), kitchen:vendors!vendor_id(name), order:orders!order_id(person:profiles!user_id(full_name))', { count: 'exact' });
          if (search) { const s = await ownerFilter(search, 'delivery_partner_id', 'order_id'); if (!s) return null; q = q.or(s); }
          if (f.rider) q = q.eq('delivery_partner_id', f.rider);
          if (f.from) q = q.gte('collected_at', dayStart(f.from));
          if (f.to) q = q.lte('collected_at', dayEnd(f.to));
          return q.order(sort, { ascending: up }).order('id').range(from, to);
        }} />}
      {tab === 'due' && <List<Due> key="due" name="due" columns={DUE} sort="created_at" search="Customer, phone or order number" file="cash-to-collect" rowKey={(o) => o.id} href={(o) => `/orders/view/?id=${o.id}`} empty="Nothing left to collect" filters={[{ key: 'rider', label: 'Rider', options: riders }]}
        load={async ({ search, filters: f, sort, up, from, to }) => {
          let q = db.from('orders').select('id, amount, status, payment_status, created_at, start_date, person:profiles!user_id(full_name, phone), kitchen:vendors!vendor_id(name), rider:profiles!delivery_partner_id(full_name)', { count: 'exact' }).in('payment_status', ['PENDING', 'PARTIAL']).not('status', 'in', `(${ORDER.find((g) => g.key === 'ended')!.values.join(',')})`).or('order_type.is.null,order_type.eq.NORMAL').or('payment_method.is.null,payment_method.neq.upi');
          if (search) { const s = await ownerFilter(search); if (!s) return null; q = q.or(s); }
          if (f.rider) q = q.eq('delivery_partner_id', f.rider);
          return q.order(sort, { ascending: up }).order('id').range(from, to);
        }} />}
      {tab === 'upi' && <UpiToCheck />}
      {tab === 'records' && <List<Pay> key="records" name="payments" columns={PAY} sort="created_at" search="Customer, phone or order number" file="payments" rowKey={(p) => p.id} href={(p) => `/orders/view/?id=${p.order_id}`} empty="No UPI payments or refunds" filters={[{ key: 'kind', label: 'Record', options: [{ value: 'refunded', label: 'Refunds' }, { value: 'captured', label: 'Received' }, { value: 'submitted', label: 'To check' }, { value: 'failed', label: 'Not found' }] }, ...dates]}
        load={async ({ search, filters: f, sort, up, from, to }) => {
          let q = db.from('payments').select('id, order_id, amount, status, method, note, reference, created_at, person:profiles!user_id(full_name)', { count: 'exact' });
          if (search) { const s = await ownerFilter(search, 'user_id', 'order_id'); if (!s) return null; q = q.or(s); }
          if (f.kind) q = q.eq('status', f.kind);
          if (f.from) q = q.gte('created_at', dayStart(f.from));
          if (f.to) q = q.lte('created_at', dayEnd(f.to));
          return q.order(sort, { ascending: up }).order('id').range(from, to);
        }} />}
    </>
  );
}
