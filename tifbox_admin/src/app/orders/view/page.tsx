'use client';
import { useQuery } from '@tanstack/react-query';
import { Ban, IndianRupee, MapPin, Truck } from 'lucide-react';
import Link from 'next/link';
import { useState, type ReactNode } from 'react';
import { AppError, db, get, rpc } from '@/lib/db';
import { date, dateTime, money, phone, ref, titled, weekday } from '@/lib/format';
import { mealGroup, mealTypeName, orderGroup, slotName } from '@/lib/status';
import { ChangeAddress, FOR_MEALS, forSlot } from '@/features/addresses';
import { MapLink, MealStatus, OrderStatus, PERSON, PLACE_COLUMNS, PayStatus, isId, payMethod, placeText, useId2, useKitchens, useRiders, type Named, type Person, type Place } from '@/features/shared';
import { UpiState, useUpiPayments } from '@/features/upi';
import { MealDialog, canChange, type MealRef } from '@/features/meal-status';
import { Badge, Button, Card, Empty, Facts, Load, Note, PageHead } from '@/ui/controls';
import { FormDialog } from '@/ui/form';
import { Table, Two } from '@/ui/list';
import { useShell } from '@/ui/overlay';

interface Meal extends MealRef { kitchen: Named | null; rider: Person | null; delivered_at: string | null; address: Place | null }
interface Order {
  id: string; created_at: string; amount: number; status: string; payment_status: string; payment_method: string | null; start_date: string | null; meal_type: string | null; slot: string | null; quantity: number | null;
  discount?: number | null; coupon_code?: string | null; wallet_used: number | null; delivery_charge: number | null; customer_address: string | null; vendor_id: string | null; delivery_partner_id: string | null; credit_request_status: string | null;
  person: Person | null; plan: Named | null; kitchen: Named | null; rider: Person | null;
}
/** Lunch or dinner of an order whose two deliveries are kept apart. */
interface Delivery { slot: 'lunch' | 'dinner'; vendor_id: string | null; address_text: string | null; accepted_at: string | null; kitchen: Named | null; address: Place | null }
interface Money { paid: number; refunded: number; due: number }
interface Event { at: string; text: string; by: string | null; more?: string | null }

async function history(id: string): Promise<Event[]> {
  const optional = async <T,>(p: Promise<T[]>) => { try { return await p; } catch (e) { if (e instanceof AppError && e.kind === 'denied') return []; throw e; } };
  const [moves, logs, notes] = await Promise.all([
    optional(get<{ changed_at: string; new_status: string; metadata: { reason?: string } | null; changed_by: string | null; meal_ledger_id: string | null }[]>(db.from('order_status_logs').select('changed_at, new_status, metadata, changed_by, meal_ledger_id').eq('order_id', id).order('changed_at', { ascending: false }).limit(100))),
    optional(get<{ assigned_at: string; note: string | null; k: Named | null; r: Person | null; by: Person | null }[]>(db.from('order_vendor_assignments').select('assigned_at, note, k:vendors!new_vendor_id(name), r:profiles!new_rider_id(full_name), by:profiles!assigned_by(full_name)').eq('order_id', id).order('assigned_at', { ascending: false }).limit(50))),
    optional(get<{ created_at: string; action: string; details: Record<string, unknown> | null; by: Person | null }[]>(db.from('audit_logs').select('created_at, action, details, by:profiles!admin_id(full_name)').eq('entity_id', id).order('created_at', { ascending: false }).limit(50))),
  ]);
  const ids = [...new Set(moves.map((m) => m.changed_by).filter(Boolean))] as string[];
  const names = new Map(ids.length ? (await get<{ id: string; full_name: string }[]>(db.from('profiles').select('id, full_name').in('id', ids))).map((p) => [p.id, p.full_name]) : []);
  return [
    ...moves.map((m) => ({ at: m.changed_at, text: `${m.meal_ledger_id ? 'Meal' : 'Order'}: ${titled(m.new_status)}`, by: names.get(m.changed_by ?? '') ?? null, more: m.metadata?.reason })),
    ...logs.map((l) => ({ at: l.assigned_at, text: `Given to ${[l.k?.name, l.r?.full_name].filter(Boolean).join(' and ') || 'nobody'}`, by: l.by?.full_name ?? null, more: l.note })),
    ...notes.map((n) => ({ at: n.created_at, text: titled(n.action), by: n.by?.full_name ?? null, more: [n.details?.reason, n.details?.note, n.details?.amount !== undefined && money(n.details.amount as number)].filter(Boolean).join(', ') })),
  ].sort((a, b) => b.at.localeCompare(a.at));
}

export default function OrderPage() {
  const id = useId2();
  const { ask, run } = useShell();
  const kitchens = useKitchens(), riders = useRiders();
  const [open, setOpen] = useState<'assign' | 'refund' | 'address' | null>(null);
  const [slot, setSlot] = useState<string>();
  const change = (what: 'assign' | 'address', only?: string) => { setSlot(only); setOpen(what); };
  const [meal, setMeal] = useState<Meal | null>(null);
  const q = useQuery({ queryKey: ['order', id], enabled: isId(id), refetchInterval: 60_000, queryFn: async () => get<Order | null>(db.from('orders').select(`discount, coupon_code, id, created_at, amount, status, payment_status, payment_method, start_date, meal_type, slot, quantity, wallet_used, delivery_charge, customer_address, vendor_id, delivery_partner_id, credit_request_status, person:profiles!user_id(${PERSON}), plan:plans!plan_id(name), kitchen:vendors!vendor_id(name), rider:profiles!delivery_partner_id(${PERSON})` as string).eq('id', id).maybeSingle()) });
  const meals = useQuery({ queryKey: ['order-meals', id], enabled: isId(id), refetchInterval: 60_000, queryFn: () => get<Meal[]>(db.from('meals_ledger').select(`id, order_id, status, delivery_date, slot, delivered_at, vendor_id, delivery_partner_id, kitchen:vendors!vendor_id(name), rider:profiles!delivery_partner_id(full_name), address:addresses!address_id(${PLACE_COLUMNS})`).eq('order_id', id).order('delivery_date').order('slot').limit(200)) });
  const parts = useQuery({ queryKey: ['order-deliveries', id], enabled: isId(id), refetchInterval: 60_000, queryFn: () => get<Delivery[]>(db.from('order_deliveries').select(`slot, vendor_id, address_text, accepted_at, kitchen:vendors!vendor_id(name), address:addresses!address_id(${PLACE_COLUMNS})`).eq('order_id', id).order('slot', { ascending: false })) });
  const pay = useQuery({ queryKey: ['order-money', id], enabled: Boolean(q.data), queryFn: async () => (await rpc<Money[]>('admin_order_money', { p_order_id: id }))[0] });
  const upi = useUpiPayments(id, q.data?.payment_method === 'upi');
  const events = useQuery({ queryKey: ['order-history', id], enabled: isId(id), queryFn: () => history(id) });
  if (!isId(id)) return <Empty title="No order chosen"><Link href="/orders/">See all orders</Link></Empty>;

  return (
    <Load q={q} rows={8}>{(o) => {
      if (!o) return <Empty title="This order does not exist"><Link href="/orders/">See all orders</Link></Empty>;
      const ended = orderGroup(o.status).key === 'ended', done = orderGroup(o.status).key === 'done';
      const due = ended ? 0 : Number(pay.data?.due ?? 0);
      // The order keeps the address it was placed with, and the meals know where they really go.
      const next = meals.data?.find((m) => !['done', 'ended'].includes(mealGroup(m.status).key));
      const place = (next ?? meals.data?.at(-1))?.address;
      const two = parts.data ?? [], apart = two.length > 0;
      const mine = (s: string) => meals.data?.filter((m) => slotName(m.slot).toLowerCase() === s) ?? [];
      const nextOf = (s: string) => mine(s).find((m) => !['done', 'ended'].includes(mealGroup(m.status).key));
      const choose = Boolean(parts.data && mine('lunch').length && mine('dinner').length);
      const chosen = two.find((d) => d.slot === slot);
      const left = pay.data ? Number(pay.data.paid) - Number(pay.data.refunded) : 0;
      const cancel = async () => {
        const reason = await ask({ title: `Cancel order ${ref(o.id)}?`, body: 'Meals that are not delivered yet are cancelled and the customer is told. Money already paid is not returned by this. Record a refund afterwards.', action: 'Cancel the order', danger: true, reason: 'Reason' });
        if (reason) await run(() => rpc('admin_cancel_order', { p_order_id: o.id, p_reason: reason }), 'Order cancelled.');
      };
      return (
        <>
          <PageHead back={{ href: '/orders/', label: 'Orders' }} title={`Order ${ref(o.id)}`} sub={<><OrderStatus value={o.status} /><PayStatus value={o.payment_status} /><span>Placed {dateTime(o.created_at)}</span></>}>
            {!ended && !done && <Button icon={Truck} onClick={() => change('assign')}>Change kitchen or rider</Button>}
            {next && !ended && o.person && <Button icon={MapPin} onClick={() => change('address')}>Change address</Button>}
            {left > 0 && <Button icon={IndianRupee} onClick={() => setOpen('refund')}>Record refund</Button>}
            {!ended && !done && <Button icon={Ban} onClick={() => void cancel()}>Cancel order</Button>}
          </PageHead>
          <div className="cols">
            <div className="stack">
              {apart && <Card title="Lunch and dinner are kept apart" flush><Table rows={two} rowKey={(d) => d.slot} columns={[
                { key: 'slot', label: 'Meal', cell: (d) => slotName(d.slot) },
                { key: 'kitchen', label: 'Kitchen', cell: (d) => (d.vendor_id ? <Two a={<Link className="link" href={`/kitchens/view/?id=${d.vendor_id}`}>{d.kitchen?.name}</Link>} b={ended || done ? null : d.accepted_at ? 'Accepted' : 'Has not accepted yet'} /> : <Badge tone="bad">Needs a kitchen</Badge>) },
                { key: 'address', label: 'Address', cell: (d) => <Two a={placeText(d.address) || d.address_text || '–'} b={<MapLink a={d.address} />} /> },
                { key: 'rider', label: 'Next rider', cell: (d) => (nextOf(d.slot)?.rider?.full_name ?? (nextOf(d.slot) ? 'None yet' : '–')) },
              ]} actions={(d) => !ended && !done && nextOf(d.slot) && <><Button small onClick={() => change('assign', d.slot)} aria-label={`Change kitchen or rider for ${d.slot}`}>Kitchen or rider</Button><Button small onClick={() => change('address', d.slot)} aria-label={`Change address for ${d.slot}`}>Address</Button></>} /></Card>}
              <Card title="Meals" flush><Load q={meals}>{(rows) => rows.length ? (
                <Table rows={rows} rowKey={(m) => m.id} columns={[
                  { key: 'day', label: 'Date', cell: (m) => weekday(m.delivery_date) },
                  { key: 'slot', label: 'Meal', cell: (m) => slotName(m.slot) },
                  ...(apart ? [{ key: 'kitchen', label: 'Kitchen', cell: (m: Meal) => m.kitchen?.name ?? 'None yet' }] : []),
                  { key: 'rider', label: 'Rider', cell: (m) => m.rider?.full_name ?? 'None yet' },
                  { key: 'status', label: 'Status', cell: (m) => <MealStatus value={m.status} /> },
                ]} actions={(m) => canChange(m, due) && <Button small onClick={() => setMeal(m)}>Update</Button>} />
              ) : <Empty title="No meals are planned for this order">{o.credit_request_status === 'PENDING' ? 'It is a pay later request that nobody has decided yet.' : undefined}</Empty>}</Load></Card>
              <Card title="History"><Load q={events}>{(list) => list.length ? <ol className="timeline">{list.map((e, i) => <li key={i}>{e.text}{e.more && <> ({e.more})</>}<small>{dateTime(e.at)}{e.by && `, ${e.by}`}</small></li>)}</ol> : <p className="muted">Nothing has been changed yet.</p>}</Load></Card>
            </div>
            <div className="stack">
              <Card title="Customer"><Facts items={[
                ['Name', o.person ? <Link key="n" className="link" href={`/customers/view/?id=${o.person.id}`}>{o.person.full_name}</Link> : 'Removed account'],
                ['Phone', o.person?.phone ? <a key="p" className="link" href={`tel:+91${o.person.phone.slice(-10)}`}>{phone(o.person.phone)}</a> : null],
                ...(apart ? [] : [['Address', placeText(place) || o.customer_address], ['Map', <MapLink key="m" a={place} />]] as [string, ReactNode][]),
              ]} /></Card>
              <Card title="Plan"><Facts items={[['Plan', o.plan?.name], ['Meal type', mealTypeName(o.meal_type)], ['Meals', slotName(o.slot)], ['Starts', date(o.start_date)], ['Quantity', o.quantity ?? 1], ...(apart ? [] : [['Kitchen', o.kitchen ? <Link key="k" className="link" href={`/kitchens/view/?id=${o.vendor_id}`}>{o.kitchen.name}</Link> : null], ['Rider', o.rider ? <Link key="r" className="link" href={`/riders/view/?id=${o.rider.id}`}>{o.rider.full_name}</Link> : 'None yet']] as [string, ReactNode][])]} /></Card>
              <Card title="Money">
                <Facts items={[
                  ['Plan price', money(Number(o.amount) + Number(o.wallet_used ?? 0) + Number(o.discount ?? 0))],
                  ...(o.discount ? [['Discount', `−${money(o.discount)}${o.coupon_code ? ` (${o.coupon_code})` : ''}`] as [string, string]] : []),
                  ...(o.wallet_used ? [['From wallet', `−${money(o.wallet_used)}`] as [string, string]] : []),
                  ['To pay', money(o.amount)], ['Method', payMethod(o.payment_method)],
                  ...(pay.data ? [['Paid', money(pay.data.paid)], ['Refunded', money(pay.data.refunded)], ['Still due', money(pay.data.due)]] as [string, string][] : []),
                ]} />
                {o.payment_method === 'upi' && <UpiState q={upi} paid={o.payment_status === 'PAID'} ended={ended} />}
                {pay.error && <Note tone="bad">{pay.error.message}</Note>}
              </Card>
            </div>
          </div>
          {open === 'address' && o.person?.id && <ChangeAddress order={o.id} person={o.person.id} choose={choose} slot={slot} onClose={() => setOpen(null)} />}
          {meal && <MealDialog meal={meal} due={due} onClose={() => setMeal(null)} />}
          {open === 'assign' && <FormDialog title="Change kitchen or rider" onClose={() => setOpen(null)} submit="Save" done="Saved. The kitchen and rider see it now."
            initial={chosen ? { slot, vendor: chosen.vendor_id, rider: nextOf(chosen.slot)?.delivery_partner_id } : { slot: 'both', vendor: o.vendor_id, rider: o.delivery_partner_id }}
            note={<Note>This applies to the meals that are not finished yet.</Note>}
            fields={[...(choose ? [FOR_MEALS] : []), { name: 'vendor', label: 'Kitchen', type: 'select', required: true, options: kitchens }, { name: 'rider', label: 'Rider', type: 'select', options: riders }, { name: 'note', label: 'Note', maxLength: 200 }]}
            onSubmit={(v) => rpc('admin_override_order_assignment', { p_order_id: o.id, p_vendor_id: v.vendor, p_delivery_partner_id: v.rider, p_note: v.note, ...forSlot(v) })} />}
          {open === 'refund' && <FormDialog title="Record a refund" onClose={() => setOpen(null)} submit="Record refund" done="Refund recorded." initial={{ amount: left, method: 'wallet' }}
            note={<Note>Up to {money(left)} can be returned. Wallet refunds reach the customer at once. For cash, UPI or bank, return the money yourself first: this only records it.{o.payment_method === 'upi' && ' The customer paid the kitchen, so settle this amount with the kitchen in its next payout.'}</Note>}
            fields={[
              { name: 'amount', label: 'Amount', type: 'money', required: true, min: 1, max: left, half: true },
              { name: 'method', label: 'Returned by', type: 'select', required: true, half: true, options: [{ value: 'wallet', label: 'TIFBOX wallet' }, { value: 'upi', label: 'UPI' }, { value: 'cash', label: 'Cash' }, { value: 'bank', label: 'Bank transfer' }] },
              { name: 'note', label: 'Reason', type: 'area', required: true, minLength: 3, maxLength: 300 },
            ]} onSubmit={(v) => rpc('admin_record_refund', { p_order_id: o.id, p_amount: v.amount, p_method: v.method, p_note: v.note })} />}
        </>
      );
    }}</Load>
  );
}
