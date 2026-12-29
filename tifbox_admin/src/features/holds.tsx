'use client';
import { useQuery } from '@tanstack/react-query';
import { CalendarOff, Play } from 'lucide-react';
import { useState } from 'react';
import { db, get, rpc } from '@/lib/db';
import { addDays, date, dateTime, dayOf, daysBetween, plural, today } from '@/lib/format';
import { slotName } from '@/lib/status';
import { Badge, Button, Card, Empty, Load, Note } from '@/ui/controls';
import { FormDialog } from '@/ui/form';
import { Table, Two } from '@/ui/list';

export interface Hold { id: string; start_date: string; end_date: string; planned_end: string; slots: string[]; for_everyone: boolean; reason: string; created_at: string; created_by: string | null; resumed_from: string | null; resumed_at: string | null; resumed_by: string | null; meals: number; customers: string[] }
export const days = (from: string, to: string) => (from === to ? date(from) : `${date(from)} to ${date(to)}`);
/** A hold taken back before its first day has no days left. */
export function holdState(h: Pick<Hold, 'start_date' | 'end_date' | 'resumed_at'>, now = today()): 'Taken back' | 'Over' | 'On hold now' | 'Planned' {
  if (h.end_date < h.start_date) return 'Taken back';
  return h.end_date < now ? 'Over' : h.start_date <= now ? 'On hold now' : 'Planned';
}
const LAST = 31;

/** Days on which a kitchen does not deliver. The same database functions as in the kitchen app. */
export function KitchenHolds({ id }: { id: string }) {
  const [open, setOpen] = useState<Hold | 'new' | null>(null);
  const [request, setRequest] = useState('');
  const q = useQuery({ queryKey: ['kitchen-holds', id], queryFn: () => rpc<Hold[]>('kitchen_hold_list', { p_vendor_id: id }) });
  // Also the plans of which this kitchen cooks only lunch or only dinner.
  const plans = useQuery({ queryKey: ['kitchen-plans', id], enabled: open === 'new', queryFn: async () => (await get<{ id: string; remaining_meals: number; person: { full_name: string } | null; plan: { name: string } | null }[]>(
    db.from('subscriptions').select('id, remaining_meals, person:profiles!user_id(full_name), plan:plans!plan_id(name), mine:meals_ledger!subscription_id!inner(id)').eq('mine.vendor_id', id).limit(1, { referencedTable: 'mine' }).in('status', ['active', 'paused']).gte('expiry_date', `${today()}T00:00:00+05:30`).gt('remaining_meals', 0).order('expiry_date').limit(500)))
    .map((s) => ({ value: s.id, label: `${s.person?.full_name ?? 'Removed account'}, ${s.plan?.name ?? 'plan'}, ${plural(s.remaining_meals, 'meal')} left` })) }).data ?? [];
  const first = (h: Hold) => { const t = addDays(today(), 1); return h.start_date > t ? h.start_date : t; };
  return (
    <Card title="Days without deliveries" flush action={<Button small icon={CalendarOff} onClick={() => { setRequest(crypto.randomUUID()); setOpen('new'); }}>Hold deliveries</Button>}>
      <Load q={q}>{(rows) => rows.length ? <Table rows={rows} rowKey={(h) => h.id} columns={[
        { key: 'd', label: 'Days', cell: (h) => { const back = holdState(h) === 'Taken back'; return <Two a={days(h.start_date, back ? h.planned_end : h.end_date)} b={['lunch', 'dinner'].filter((x) => h.slots.includes(x)).map(slotName).join(' and ')} />; } },
        { key: 'w', label: 'For', cell: (h) => <Two a={h.for_everyone ? 'All customers' : 'Chosen customers'} b={h.customers.length > 3 ? `${h.customers.slice(0, 3).join(', ')} and ${h.customers.length - 3} more` : h.customers.join(', ')} /> },
        { key: 'r', label: 'Reason', cell: (h) => <Two a={h.reason} b={`${h.created_by ?? 'Removed account'}, ${dateTime(h.created_at)}`} /> },
        { key: 'm', label: 'Meals moved', right: true, cell: (h) => h.meals },
        { key: 's', label: 'Status', cell: (h) => { const s = holdState(h); return <span><Badge tone={s === 'On hold now' ? 'warn' : s === 'Planned' ? 'info' : 'neutral'}>{s}</Badge>{h.resumed_at && <span className="muted"> Ended early by {h.resumed_by ?? 'a removed account'}</span>}</span>; } },
      ]} actions={(h) => !h.resumed_at && h.end_date > today() && <Button small icon={Play} onClick={() => setOpen(h)}>Start again</Button>} /> : <Empty title="Never on hold">Meals of held days move to the end of each plan. Nobody loses a meal.</Empty>}</Load>
      {open === 'new' && <FormDialog title="Hold deliveries" onClose={() => setOpen(null)} submit="Hold deliveries" done="On hold. The customers were told." initial={{ from: addDays(today(), 1), to: addDays(today(), 1), slots: ['lunch', 'dinner'], who: 'all' }}
        note={<Note>Meals of these days move behind the last meal of each plan, and the plan ends that much later. No meal is used up. Customers get a message with the reason.</Note>}
        fields={[
          { name: 'from', label: 'First day', type: 'date', required: true, half: true, check: (v) => (String(v) < today() ? 'Choose today or later.' : daysBetween(today(), String(v)) > 60 ? 'Choose a day within the next 60 days.' : null) },
          { name: 'to', label: 'Last day', type: 'date', required: true, half: true, check: (v, all) => (String(v) < String(all.from) ? 'This must not be before the first day.' : daysBetween(String(all.from), String(v)) >= LAST ? `A hold can last ${LAST} days at most.` : null) },
          { name: 'slots', label: 'Meals', type: 'many', required: true, options: ['lunch', 'dinner'].map((v) => ({ value: v, label: slotName(v) })) },
          { name: 'who', label: 'For whom', type: 'select', required: true, options: [{ value: 'all', label: 'All customers, new ones too' }, { value: 'some', label: 'Only some customers' }] },
          { name: 'plans', label: 'Customers', type: 'many', required: true, options: plans, show: (v) => v.who === 'some' },
          { name: 'reason', label: 'Reason', type: 'area', required: true, minLength: 3, maxLength: 200, help: 'Customers can read it.' },
        ]}
        onSubmit={(v) => rpc('kitchen_place_hold', { p_id: request, p_start: v.from, p_end: v.to, p_slots: v.slots, p_subscriptions: v.who === 'some' ? v.plans : null, p_reason: v.reason, p_vendor_id: id })} />}
      {open && open !== 'new' && <FormDialog title="Start delivering again" onClose={() => setOpen(null)} submit="Start again" done="Saved. The customers were told." initial={{ from: first(open) }}
        note={<Note>Meals from this day on go back to their own day, and the plans end earlier again. Choose {date(open.start_date)} to take back the whole hold.</Note>}
        fields={[{ name: 'from', label: 'Deliver again from', type: 'date', required: true, check: (v) => (String(v) < first(open) || String(v) > open.end_date ? `Choose a day from ${date(first(open))} to ${date(open.end_date)}.` : null) }]}
        onSubmit={(v) => rpc('kitchen_resume_hold', { p_id: open.id, p_from: v.from })} />}
    </Card>
  );
}

interface Moved { id: number; original_date: string; moved_to: string; slot: string; restored_at: string | null; hold: { reason: string; start_date: string; kitchen: { name: string } | null } | null }
/** Every meal of one plan that a kitchen moved, for the plan details. */
export function PlanHolds({ id }: { id: string }) {
  const q = useQuery({ queryKey: ['plan-holds', id], queryFn: () => get<Moved[]>(db.from('kitchen_hold_meals').select('id, original_date, moved_to, slot, restored_at, hold:kitchen_holds!hold_id(reason, start_date, kitchen:vendors!vendor_id(name))').eq('subscription_id', id).order('original_date', { ascending: false }).limit(200)) });
  if (!q.data?.length) return null;
  const added = new Set(q.data.filter((m) => !m.restored_at).map((m) => m.original_date)).size;
  return <div><h3>Moved by the kitchen</h3><p className="muted">{added ? `${plural(added, 'day')} added to the end of this plan.` : 'Every meal is back on its own day.'}</p>
    <ul className="timeline">{q.data.map((m) => <li key={m.id}>{slotName(m.slot)} of {date(m.original_date)} {m.restored_at ? 'went back to its day' : `moved to ${date(m.moved_to)}`}<small>{[m.hold?.kitchen?.name, m.hold?.reason].filter(Boolean).join(': ')}</small></li>)}</ul></div>;
}
export const holdText = (s: { hold_start_date: string | null; hold_end_date: string | null; hold_reason: string | null }) => (s.hold_start_date && s.hold_end_date && s.hold_end_date >= today() ? `${days(s.hold_start_date, s.hold_end_date)}${s.hold_reason ? `: ${s.hold_reason}` : ''}` : null);
export const heldNow = (s: { hold_start_date: string | null; hold_end_date: string | null }) => Boolean(s.hold_start_date && s.hold_end_date && s.hold_start_date <= today() && dayOf(s.hold_end_date) >= today());
