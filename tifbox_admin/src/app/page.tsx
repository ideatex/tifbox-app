'use client';
import { useQuery } from '@tanstack/react-query';
import { ChevronRight } from 'lucide-react';
import Link from 'next/link';
import { count, db, get, readAll } from '@/lib/db';
import { addDays, date, dayEnd, dayOf, dayStart, money, num, plural, time, today, weekday } from '@/lib/format';
import { MEAL, ORDER, SLOT_VALUES, mealGroup, orderGroup, slotName } from '@/lib/status';
import { useAdmin } from '@/shell/session';
import { Card, Empty, Load, PageHead } from '@/ui/controls';
import { BarChart } from '@/ui/chart';

interface Meal { id: string; slot: string; status: string; delivery_partner_id: string | null; vendor_id: string | null }
const head = (table: string) => db.from(table).select('id', { count: 'exact', head: true });
const OVER = ORDER.filter((g) => ['ended', 'done'].includes(g.key)).flatMap((g) => g.values);
const COOKING_ORDER = ['new', 'accepted', 'cooking', 'packed', 'way', 'done'];

export default function Today() {
  const { admin } = useAdmin();
  const day = today();
  const meals = useQuery({ queryKey: ['today-meals', day], refetchInterval: 60_000, queryFn: async () => (await readAll<Meal>((a, b) => db.from('meals_ledger').select('id, slot, status, delivery_partner_id, vendor_id').eq('delivery_date', day).order('id').range(a, b))).rows });
  const numbers = useQuery({ queryKey: ['today-numbers', day], refetchInterval: 60_000, queryFn: async () => {
    const [cash, orders, plans, people] = await Promise.all([
      readAll<{ amount: number }>((a, b) => db.from('cash_collections').select('amount').gte('collected_at', dayStart(day)).lte('collected_at', dayEnd(day)).order('id').range(a, b)),
      count(head('orders').gte('created_at', dayStart(day))),
      count(head('subscriptions').eq('status', 'active').gte('expiry_date', dayStart(day))),
      count(head('profiles').eq('role', 'customer').gte('created_at', dayStart(addDays(day, -6)))),
    ]);
    return { cash: cash.rows.reduce((s, r) => s + Number(r.amount), 0), orders, plans, people };
  } });
  const todo = useQuery({ queryKey: ['todo', day], refetchInterval: 60_000, queryFn: async () => {
    const [orders, credit, kitchens, photos, ending, support, halves, upi] = await Promise.all([
      count(head('orders').in('status', ORDER[0].values).or('order_type.is.null,order_type.eq.NORMAL')),
      count(head('orders').eq('credit_request_status', 'PENDING')),
      count(db.from('vendors').select('id', { count: 'exact', head: true }).is('deleted_at', null).eq('is_approved', false)),
      get<{ vendor_id: string }[]>(db.from('vendor_images').select('vendor_id').or('approved.is.null,approved.eq.false').limit(200)),
      count(head('subscriptions').eq('status', 'active').gte('expiry_date', dayStart(day)).lte('expiry_date', dayEnd(addDays(day, 3)))),
      count(head('support_tickets').eq('status', 'open')),
      count(db.from('order_deliveries').select('order_id, order:orders!order_id!inner(status)', { count: 'exact', head: true }).is('vendor_id', null).not('order.status', 'in', `(${OVER.join(',')})`)),
      count(head('payments').eq('status', 'submitted')),
    ]);
    return { orders, credit, kitchens, photos, ending, support, halves, upi };
  } });
  const sales = useQuery({ queryKey: ['today-sales', day], staleTime: 300_000, queryFn: async () => {
    const from = addDays(day, -13);
    const { rows } = await readAll<{ amount: number; wallet_used: number | null; status: string; created_at: string }>((a, b) => db.from('orders').select('amount, wallet_used, status, created_at').gte('created_at', dayStart(from)).order('id').range(a, b));
    const sum = new Map<string, number>();
    for (const o of rows) if (orderGroup(o.status).key !== 'ended') sum.set(dayOf(o.created_at), (sum.get(dayOf(o.created_at)) ?? 0) + Number(o.amount) + Number(o.wallet_used ?? 0));
    return Array.from({ length: 14 }, (_, i) => { const d = addDays(from, i); return { label: weekday(d), short: date(d), value: sum.get(d) ?? 0 }; });
  } });
  const open = (meals.data ?? []).filter((m) => !['done', 'ended', 'held'].includes(mealGroup(m.status).key));
  const riderless = open.filter((m) => !m.delivery_partner_id).length;
  const list = todo.data && [
    [todo.data.orders, 'orders waiting for a kitchen to accept', '/orders/?status=new'],
    [todo.data.upi, 'UPI payments to check', '/payments/?tab=upi'],
    [todo.data.halves, 'orders need a kitchen for lunch or dinner', '/orders/?kitchen=none'],
    [riderless, "of today's meals have no rider", '/deliveries/?rider=none'],
    [open.filter((m) => !m.vendor_id).length, "of today's meals have no kitchen", '/deliveries/?kitchen=none'],
    [todo.data.support, 'support messages to answer', '/support/'],
    [todo.data.credit, 'pay later requests to decide', '/pay-later/'],
    [todo.data.kitchens, 'kitchens waiting for approval', '/kitchens/?state=waiting'],
    [todo.data.photos.length, 'kitchen photos to check', `/kitchens/view/?id=${todo.data.photos[0]?.vendor_id}&tab=photos`],
    [todo.data.ending, 'plans end in the next 3 days', '/subscriptions/?ending=3'],
  ].filter(([n]) => Number(n) > 0) as [number, string, string][];

  return (
    <div className="stack">
      <PageHead title={`Hello, ${admin.full_name.split(' ')[0]}`} sub={<>{weekday(day)}{meals.dataUpdatedAt > 0 && <span>Updated at {time(new Date(meals.dataUpdatedAt).toISOString())}</span>}</>} />
      <Load q={meals} rows={5}>{(rows) => (
        <div className="runs">
          {['Breakfast', 'Lunch', 'Dinner'].filter((s) => s !== 'Breakfast' || rows.some((m) => slotName(m.slot) === s)).map((slot) => {
            const mine = rows.filter((m) => SLOT_VALUES[slot].includes(m.slot));
            const live = mine.filter((m) => !['ended', 'held'].includes(mealGroup(m.status).key));
            const n = (k: string) => mine.filter((m) => mealGroup(m.status).key === k).length;
            const aside = [n('held') && `${n('held')} on hold`, n('ended') && `${n('ended')} cancelled`].filter(Boolean).join(', ');
            return (
              <Card key={slot} title={slot} action={<Link className="link" href={`/deliveries/?slot=${slot}`}>See all</Link>}>
                <div className="run-top"><strong>{n('done')} of {live.length}</strong><span>delivered{aside && ` (${aside})`}</span></div>
                <div className="run-track" aria-hidden><span style={{ width: `${live.length ? (n('done') / live.length) * 100 : 0}%` }} /></div>
                <div className="run-steps">
                  {COOKING_ORDER.map((k) => <Link key={k} href={`/deliveries/?slot=${slot}&status=${k}`} className={n(k) === 0 ? 'none' : k === 'new' ? 'late' : undefined}><b>{n(k)}</b>{MEAL.find((g) => g.key === k)!.label}</Link>)}
                </div>
              </Card>
            );
          })}
        </div>
      )}</Load>
      <Load q={numbers} rows={2}>{(d) => (
        <div className="figures">
          <div className="figure"><span>Cash collected today</span><strong>{money(d.cash)}</strong></div>
          <div className="figure"><span>Orders placed today</span><strong>{num(d.orders)}</strong></div>
          <div className="figure"><span>Running plans</span><strong>{num(d.plans)}</strong></div>
          <div className="figure"><span>New customers, 7 days</span><strong>{num(d.people)}</strong></div>
        </div>
      )}</Load>
      <div className="cols">
        <Card title="Order value, last 14 days"><Load q={sales}>{(b) => <BarChart bars={b} format={money} title="Value of orders placed each day, without cancelled orders" />}</Load></Card>
        <Card title="Needs attention" flush><Load q={todo}>{() => list!.length ? <div className="todo">{list!.map(([n, text, href]) => <Link key={text} href={href}><b>{n}</b>{text}<ChevronRight aria-hidden /></Link>)}</div> : <Empty title="All clear">{plural(open.length, 'meal')} still to deliver today.</Empty>}</Load></Card>
      </div>
    </div>
  );
}
