'use client';
import { db } from '@/lib/db';
import { date, dateTime, dayEnd, dayStart, money, phone, ref } from '@/lib/format';
import { ORDER, PAYMENT, orderGroup } from '@/lib/status';
import { OrderStatus, PayStatus, ownerFilter, useKitchens, type Named, type Person } from '@/features/shared';
import { PageHead } from '@/ui/controls';
import { List, Two, type Column } from '@/ui/list';

interface Row { id: string; created_at: string; amount: number; wallet_used: number | null; status: string; payment_status: string; start_date: string | null; person: Person | null; plan: Named | null; kitchen: Named | null; rider: Person | null; deliveries?: { slot: string; vendor_id: string | null; kitchen: Named | null }[] }
/** Two names when lunch and dinner come from different kitchens. */
const cooks = (o: Row) => (o.deliveries?.length ? [...new Set([...o.deliveries].sort((a, b) => b.slot.localeCompare(a.slot)).map((d) => d.kitchen?.name ?? 'Needs a kitchen'))].join(' and ') : o.kitchen?.name);
const COLUMNS: Column<Row>[] = [
  { key: 'id', label: 'Order', cell: (o) => <Two a={ref(o.id)} b={dateTime(o.created_at)} />, csv: (o) => ref(o.id), sort: 'created_at' },
  { key: 'who', label: 'Customer', cell: (o) => <Two a={o.person?.full_name ?? 'Removed account'} b={phone(o.person?.phone)} />, csv: (o) => o.person?.full_name },
  { key: 'plan', label: 'Plan', cell: (o) => <Two a={o.plan?.name ?? '–'} b={o.start_date && `from ${date(o.start_date)}`} />, csv: (o) => o.plan?.name },
  { key: 'kitchen', label: 'Kitchen', cell: (o) => cooks(o) ?? '–', csv: cooks },
  { key: 'rider', label: 'Rider', cell: (o) => o.rider?.full_name ?? 'None yet', csv: (o) => o.rider?.full_name },
  { key: 'status', label: 'Status', cell: (o) => <OrderStatus value={o.status} />, csv: (o) => orderGroup(o.status).label },
  { key: 'pay', label: 'Payment', cell: (o) => <PayStatus value={o.payment_status} />, csv: (o) => PAYMENT[o.payment_status]?.label },
  { key: 'amount', label: 'Amount', right: true, cell: (o) => (Number(o.wallet_used) ? <Two a={money(o.amount)} b={`and ${money(o.wallet_used)} from wallet`} /> : money(o.amount)), csv: (o) => Number(o.amount), sort: 'amount' },
];

const OVER = ORDER.filter((g) => ['ended', 'done'].includes(g.key)).flatMap((g) => g.values);

export default function Orders() {
  const kitchens = useKitchens();
  return (
    <>
      <PageHead title="Orders" sub="Every plan and trial that customers have ordered." />
      <List<Row> name="orders" columns={COLUMNS} sort="created_at" search="Customer, phone or order number" file="orders" rowKey={(o) => o.id} href={(o) => `/orders/view/?id=${o.id}`}
        empty="No orders yet" emptyHelp="Orders from the app appear here as soon as they are placed."
        filters={[
          { key: 'status', label: 'Status', options: ORDER.map((g) => ({ value: g.key, label: g.label })) },
          { key: 'pay', label: 'Payment', options: Object.entries(PAYMENT).map(([value, p]) => ({ value, label: p.label })) },
          { key: 'kitchen', label: 'Kitchen', options: [{ value: 'none', label: 'Lunch or dinner needs one' }, ...kitchens] },
          { key: 'from', label: 'Placed from', type: 'date' }, { key: 'to', label: 'Placed until', type: 'date' },
        ]}
        load={async ({ search, filters: f, sort, up, from, to }) => {
          let q = db.from('orders').select(`deliveries:order_deliveries(slot, vendor_id, kitchen:vendors!vendor_id(name)), ${f.kitchen ? 'part:delivery_shares(), ' : ''}id, created_at, amount, wallet_used, status, payment_status, start_date, person:profiles!user_id(full_name, phone), plan:plans!plan_id(name), kitchen:vendors!vendor_id(name), rider:profiles!delivery_partner_id(full_name)` as string, { count: 'exact' });
          if (search) { const s = await ownerFilter(search); if (!s) return null; q = q.or(s); }
          if (f.status) q = q.in('status', ORDER.find((g) => g.key === f.status)?.values ?? []);
          if (f.pay) q = q.eq('payment_status', f.pay);
          if (f.kitchen === 'none') q = q.is('part.vendor_id', null).not('part', 'is', null).not('status', 'in', `(${OVER.join(',')})`);
          else if (f.kitchen) q = q.eq('part.vendor_id', f.kitchen).or(`vendor_id.eq.${f.kitchen},part.not.is.null`);
          if (f.from) q = q.gte('created_at', dayStart(f.from));
          if (f.to) q = q.lte('created_at', dayEnd(f.to));
          return q.order(sort, { ascending: up }).order('id').range(from, to);
        }} />
    </>
  );
}
