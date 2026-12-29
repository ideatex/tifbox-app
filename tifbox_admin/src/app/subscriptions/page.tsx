'use client';
import { useQuery } from '@tanstack/react-query';
import { CalendarPlus, Pause, UtensilsCrossed } from 'lucide-react';
import Link from 'next/link';
import { useState } from 'react';
import { AppError, audit, db, get, rpc, write } from '@/lib/db';
import { addDays, date, dayEnd, dayOf, dayStart, daysBetween, phone, plural, today, weekday } from '@/lib/format';
import { slotName } from '@/lib/status';
import { PlanHolds, heldNow, holdText } from '@/features/holds';
import { MealStatus, mealValues, ownerFilter, usePlans, type Named, type Person } from '@/features/shared';
import { Badge, Button, Facts, Load, Note, PageHead } from '@/ui/controls';
import { FormDialog } from '@/ui/form';
import { List, Two, type Column } from '@/ui/list';
import { Dialog } from '@/ui/overlay';

interface Row { id: string; order_id: string | null; status: string; start_date: string; expiry_date: string; total_meals: number; remaining_meals: number; hold_start_date: string | null; hold_end_date: string | null; hold_reason: string | null; held: { count: number }[]; open: { count: number }[]; person: (Person & { id: string }) | null; plan: Named | null }
const ended = (s: Row) => s.status === 'expired' || dayOf(s.expiry_date) < today();
// The app pauses meals one by one and leaves the plan itself as it is, so the meals say whether it is paused.
const held = (s: Row) => s.held[0]?.count ?? 0, open = (s: Row) => s.open[0]?.count ?? 0;
const unplanned = (s: Row) => (ended(s) ? 0 : Math.max(0, s.remaining_meals - held(s) - open(s)));
const word = (s: Row) => (ended(s) ? 'Ended' : heldNow(s) ? 'Kitchen on hold' : s.status === 'paused' || (held(s) && !open(s)) ? 'Paused' : held(s) ? 'Partly paused' : 'Running');
const State = ({ s }: { s: Row }) => { const w = word(s); return <Badge tone={w === 'Running' ? 'good' : w === 'Ended' ? 'neutral' : 'warn'}>{w}</Badge>; };
const left = (s: Row) => { const n = daysBetween(today(), dayOf(s.expiry_date)); return n < 0 ? 'ended' : n === 0 ? 'last day' : `${plural(n, 'day')} left`; };
const COLUMNS: Column<Row>[] = [
  { key: 'who', label: 'Customer', cell: (s) => <Two a={s.person?.full_name ?? 'Removed account'} b={phone(s.person?.phone)} />, csv: (s) => s.person?.full_name },
  { key: 'plan', label: 'Plan', cell: (s) => s.plan?.name ?? '–', csv: (s) => s.plan?.name },
  { key: 'start', label: 'Started', cell: (s) => date(s.start_date), csv: (s) => dayOf(s.start_date), sort: 'start_date' },
  { key: 'end', label: 'Ends', cell: (s) => <Two a={date(s.expiry_date)} b={left(s)} />, csv: (s) => dayOf(s.expiry_date), sort: 'expiry_date' },
  { key: 'meals', label: 'Meals left', right: true, cell: (s) => <Two a={`${s.remaining_meals} of ${s.total_meals}`} b={[held(s) && `${held(s)} paused`, unplanned(s) && `${unplanned(s)} not planned`].filter(Boolean).join(', ')} />, csv: (s) => s.remaining_meals, sort: 'remaining_meals' },
  { key: 'status', label: 'Status', cell: (s) => <State s={s} />, csv: word },
];
export default function Subscriptions() {
  const plans = usePlans();
  const [shown, setShown] = useState<Row | null>(null);
  return (
    <>
      <PageHead title="Running plans" sub="What each customer has left, and when it ends." />
      <List<Row> name="subscriptions" columns={COLUMNS} sort="expiry_date" up search="Customer or phone" file="plans-running" rowKey={(s) => s.id} onOpen={setShown} empty="No plans here" emptyHelp="A plan starts when a customer orders from the app."
        filters={[
          { key: 'status', label: 'Status', initial: 'active', options: [{ value: 'active', label: 'Running' }, { value: 'paused', label: 'With paused meals' }, { value: 'hold', label: 'On hold by the kitchen' }, { value: 'expired', label: 'Ended' }] },
          { key: 'ending', label: 'Ending', options: [{ value: '3', label: 'Within 3 days' }, { value: '7', label: 'Within 7 days' }] },
          { key: 'plan', label: 'Plan', options: plans },
        ]}
        load={async ({ search, filters: f, sort, up, from, to }) => {
          const live = await mealValues('new', 'accepted', 'cooking', 'packed', 'way');
          let q = db.from('subscriptions').select('id, order_id, status, start_date, expiry_date, total_meals, remaining_meals, hold_start_date, hold_end_date, hold_reason, held:meals_ledger!subscription_id(count), open:meals_ledger!subscription_id(count), person:profiles!user_id(id, full_name, phone), plan:plans!plan_id(name)' + (f.status === 'paused' ? ', waiting:meals_ledger!subscription_id!inner(id)' : ''), { count: 'exact' })
            .eq('held.status', 'held').gte('held.delivery_date', today()).gte('open.delivery_date', today()).in('open.status', live);
          if (f.status === 'paused') q = q.eq('waiting.status', 'held').gte('waiting.delivery_date', today());
          if (search) { const s = await ownerFilter(search, 'user_id', 'order_id'); if (!s) return null; q = q.or(s); }
          if (f.status === 'expired') q = q.or(`status.eq.expired,expiry_date.lt."${dayStart(today())}"`);
          else if (f.status) q = q.in('status', ['active', 'paused']).gte('expiry_date', dayStart(today()));
          if (f.status === 'hold') q = q.gte('hold_end_date', today());
          if (f.ending) q = q.gte('expiry_date', dayStart(today())).lte('expiry_date', dayEnd(addDays(today(), Number(f.ending))));
          if (f.plan) q = q.eq('plan_id', f.plan);
          return q.order(sort, { ascending: up }).order('id').range(from, to);
        }} />
      {shown && <Detail s={shown} onClose={() => setShown(null)} />}
    </>
  );
}
interface PlanMeal { id: string; status: string; delivery_date: string; slot: string }
/** Uses the same database function as the app, one day at a time. */
async function pause(s: Row, meals: PlanMeal[], hold: boolean) {
  const days = [...new Set(meals.map((m) => m.delivery_date))];
  let n = 0;
  for (const day of days) {
    const r = await rpc<{ success: boolean; error?: string; processed_count?: number }>('bulk_toggle_meal_hold_idempotent', { p_user_id: s.person?.id, p_delivery_date: day, p_slots: [...new Set(meals.filter((m) => m.delivery_date === day).map((m) => m.slot))], p_action_type: hold ? 'HOLD' : 'RESUME', p_action_id: crypto.randomUUID(), p_actor_id: s.person?.id, p_extras: { subscription_id: s.id } });
    if (!r.success) throw new AppError('The meals could not be changed. Refresh and try again.');
    n += r.processed_count ?? 0;
  }
  await audit(hold ? 'MEALS_PAUSED' : 'MEALS_RESUMED', 'subscription', s.id, { from: days[0], to: days.at(-1), meals: n });
}
function Detail({ s, onClose }: { s: Row; onClose: () => void }) {
  const [form, setForm] = useState<'extend' | 'pause' | 'plan' | null>(null);
  const q = useQuery({ queryKey: ['plan-meals', s.id], queryFn: () => get<PlanMeal[]>(db.from('meals_ledger').select('id, status, delivery_date, slot').eq('subscription_id', s.id).order('delivery_date').order('slot').limit(400)) });
  const end = dayOf(s.expiry_date), now = today();
  const paused = (q.data ?? []).filter((m) => m.status === 'held'), missed = paused.filter((m) => m.delivery_date < now).length;
  const slots = [...new Set((q.data ?? []).map((m) => m.slot))].map((v) => ({ value: v, label: slotName(v) }));
  const spare = Math.max(0, s.remaining_meals - held(s) - open(s));
  if (form === 'extend') return (
    <FormDialog title="Extend this plan" onClose={onClose} submit="Extend plan" done="New end date saved. The customer sees it in the app." initial={{ day: addDays(end < now ? now : end, 7) }}
      note={<Note>It ends on {date(end)} now. Meals already planned keep their dates, and no new meals are planned. To deliver meals that are left over, use “Plan meals”.</Note>}
      fields={[
        { name: 'day', label: 'New end date', type: 'date', required: true, check: (v) => (String(v) <= end || String(v) < now ? 'Choose a date after the current end.' : daysBetween(end, String(v)) > 60 ? 'A plan can be extended by at most 60 days at a time.' : null) },
        { name: 'reason', label: 'Reason', type: 'area', required: true, minLength: 3, maxLength: 300 },
      ]}
      onSubmit={async (v) => {
        await write(db.from('subscriptions').update({ expiry_date: dayEnd(v.day), updated_at: new Date().toISOString(), ...(s.status === 'expired' ? { status: 'active' } : {}) }).eq('id', s.id));
        await audit('PLAN_EXTENDED', 'subscription', s.id, { from: end, to: v.day, reason: v.reason });
      }} />
  );
  if (form === 'pause') return (
    <FormDialog title="Pause or resume meals" onClose={onClose} submit="Save" done="Saved. The customer, kitchen and rider see it now." initial={{ do: 'HOLD', from: addDays(now, 1), to: addDays(now, 1) }}
      note={<Note>A paused meal is not cooked or delivered, and stays in the plan. If its day passes, plan it again with “Plan meals”. Meals the kitchen has already accepted cannot be paused.</Note>}
      fields={[
        { name: 'do', label: 'Change', type: 'select', required: true, options: [{ value: 'HOLD', label: 'Pause' }, { value: 'RESUME', label: 'Resume' }] },
        { name: 'from', label: 'From', type: 'date', required: true, half: true, check: (v) => (String(v) < now ? 'Choose today or later.' : null) },
        { name: 'to', label: 'Until', type: 'date', required: true, half: true, check: (v, all) => (String(v) < String(all.from) ? 'This must not be before the first day.' : null) },
      ]}
      onSubmit={async (v) => {
        const list = (q.data ?? []).filter((m) => m.delivery_date >= v.from && m.delivery_date <= v.to && (v.do === 'HOLD' ? ['scheduled', 'accepted'] : ['held']).includes(m.status.toLowerCase()));
        if (!list.length) throw new AppError(v.do === 'HOLD' ? 'There are no meals to pause on these days.' : 'There are no paused meals on these days.');
        await pause(s, list, v.do === 'HOLD');
      }} />
  );
  if (form === 'plan') return (
    <FormDialog title="Plan meals" onClose={onClose} submit="Plan meals" done="Meals planned. The customer was told." initial={{ from: addDays(now, 1), count: spare || 1, slots: slots.map((x) => x.value), extra: !spare }}
      note={<Note>{spare ? `${plural(spare, 'meal')} of this plan have no day yet, because they were paused, cancelled or missed.` : 'Every meal of this plan has a day.'} New meals keep the plan&apos;s kitchen, rider and address. The end date moves if it has to.</Note>}
      fields={[
        { name: 'count', label: 'Number of meals', type: 'number', whole: true, required: true, min: 1, max: 60, half: true, check: (v, all) => (!all.extra && Number(v) > spare ? `Only ${spare} are left. Tick “extra” to give more.` : null) },
        { name: 'from', label: 'First day', type: 'date', required: true, half: true, check: (v) => (String(v) < now ? 'Choose today or later.' : null) },
        { name: 'slots', label: 'Meals', type: 'many', required: true, options: slots },
        { name: 'extra', label: 'These are extra meals', type: 'check', help: 'They are added to the plan without charge.' },
        { name: 'reason', label: 'Reason', type: 'area', required: true, minLength: 3, maxLength: 300 },
      ]}
      onSubmit={(v) => rpc('admin_plan_meals', { p_subscription_id: s.id, p_from: v.from, p_count: v.count, p_slots: v.slots, p_extra: v.extra, p_reason: v.reason })} />
  );
  return (
    <Dialog title={s.person?.full_name ?? 'Plan'} side onClose={onClose}>
      <div className="dialog-body stack">
        <Facts items={[['Plan', s.plan?.name], ['Status', <State key="s" s={s} />], ['Started', date(s.start_date)], ['Ends', `${date(s.expiry_date)} (${left(s)})`], ['Meals left', `${s.remaining_meals} of ${s.total_meals}`], ['Paused', held(s) ? `${plural(held(s), 'meal')} to come` : 'No'], ['Kitchen on hold', holdText(s)], ['Not planned', spare ? `${plural(spare, 'meal')}${missed ? `, ${missed} missed while paused` : ''}` : 'None']]} />
        <div className="page-actions">
          <Button look="primary" icon={UtensilsCrossed} onClick={() => setForm('plan')} disabled={!q.data?.length}>Plan meals</Button>
          <Button icon={Pause} onClick={() => setForm('pause')} disabled={!q.data || !s.person}>Pause or resume</Button>
          <Button icon={CalendarPlus} onClick={() => setForm('extend')}>Extend plan</Button>
          {s.order_id && <Link className="btn btn-plain" href={`/orders/view/?id=${s.order_id}`}>Open the order</Link>}
          {s.person?.id && <Link className="btn btn-plain" href={`/customers/view/?id=${s.person.id}`}>Open the customer</Link>}
        </div>
        <div><h3>Meals to come</h3><Load q={q} rows={3}>{(rows) => { const list = rows.filter((m) => m.delivery_date >= now); return list.length ? <ul className="timeline">{list.map((m) => <li key={m.id}>{weekday(m.delivery_date)}, {slotName(m.slot)} <MealStatus value={m.status} /></li>)}</ul> : <p className="muted">None.</p>; }}</Load></div>
        <PlanHolds id={s.id} />
      </div>
    </Dialog>
  );
}
