'use client';
import { useState } from 'react';
import { audit, db, rpc, write } from '@/lib/db';
import { dateTime, money, phone, ref, titled } from '@/lib/format';
import { ownerFilter, type Named, type Person } from '@/features/shared';
import { Badge, Button, Note, PageHead, Tabs } from '@/ui/controls';
import { FormDialog } from '@/ui/form';
import { List, Two, useParams2, type Column } from '@/ui/list';
import { useShell } from '@/ui/overlay';

interface Req { id: string; user_id: string; amount: number; created_at: string; credit_request_status: string | null; payment_status: string; person: Person | null; plan: Named | null }
interface Credit { id: string; user_id: string; month: number; year: number; total_credits: number; used_credits: number | null; remaining_credits: number; session_type: string; is_held: boolean | null; person: Person | null; plan: Named | null }
type Tab = 'requests' | 'unpaid' | 'credits';
const REQ: Column<Req>[] = [
  { key: 'o', label: 'Order', cell: (o) => <Two a={ref(o.id)} b={dateTime(o.created_at)} />, csv: (o) => ref(o.id), sort: 'created_at' }, { key: 'w', label: 'Customer', cell: (o) => <Two a={o.person?.full_name ?? 'Removed account'} b={phone(o.person?.phone)} />, csv: (o) => o.person?.full_name },
  { key: 'p', label: 'Plan', cell: (o) => o.plan?.name ?? '–', csv: (o) => o.plan?.name }, { key: 'a', label: 'Amount', right: true, cell: (o) => money(o.amount), csv: (o) => Number(o.amount), sort: 'amount' },
];
const CREDIT: Column<Credit>[] = [
  { key: 'w', label: 'Customer', cell: (c) => <Two a={c.person?.full_name ?? 'Removed account'} b={c.plan?.name} />, csv: (c) => c.person?.full_name }, { key: 'm', label: 'Month', cell: (c) => `${String(c.month).padStart(2, '0')}/${c.year}`, csv: (c) => `${c.year}-${c.month}`, sort: 'year' }, { key: 's', label: 'Meals', cell: (c) => ({ morning: 'Lunch', evening: 'Dinner', both: 'Lunch and dinner' })[c.session_type] ?? c.session_type },
  { key: 'u', label: 'Used', right: true, cell: (c) => `${c.used_credits ?? 0} of ${c.total_credits}`, csv: (c) => c.used_credits }, { key: 'l', label: 'Left', right: true, cell: (c) => c.remaining_credits, csv: (c) => c.remaining_credits, sort: 'remaining_credits' }, { key: 'h', label: 'Status', cell: (c) => (c.is_held ? <Badge tone="warn">On hold</Badge> : <Badge tone="good">In use</Badge>) },
];
export default function PayLater() {
  const { get, set } = useParams2();
  const { ask, run } = useShell();
  const tab = (['unpaid', 'credits'].includes(get('tab')) ? get('tab') : 'requests') as Tab;
  const [settle, setSettle] = useState<Req | null>(null);
  const [adjust, setAdjust] = useState<Credit | null>(null);
  const decide = async (o: Req, yes: boolean) => {
    const note = await ask({ title: yes ? 'Approve this request?' : 'Decline this request?', body: `${o.person?.full_name ?? 'The customer'} asked to pay ${money(o.amount)} later.${yes ? ' One of their monthly orders is used.' : ' The order is cancelled.'}`, action: yes ? 'Approve' : 'Decline', danger: !yes, reason: 'Note', reasonOptional: yes });
    if (note !== null) await run(() => rpc('admin_handle_credit_request', { p_order_id: o.id, p_status: yes ? 'APPROVED' : 'REJECTED', p_note: note || null }), yes ? 'Request approved.' : 'Request declined.');
  };
  const orders = (kind: 'requests' | 'unpaid') => async ({ search, sort, up, from, to }: { search: string; sort: string; up: boolean; from: number; to: number }) => {
    let q = db.from('orders').select('id, user_id, amount, created_at, credit_request_status, payment_status, person:profiles!user_id(full_name, phone), plan:plans!plan_id(name)', { count: 'exact' });
    q = kind === 'requests' ? q.eq('credit_request_status', 'PENDING') : q.eq('payment_status', 'PAY_LATER');
    if (search) { const s = await ownerFilter(search); if (!s) return null; q = q.or(s); }
    return q.order(sort, { ascending: up }).order('id').range(from, to);
  };
  return (
    <>
      <PageHead title="Pay later" sub="Allow it for a customer on their own page, under Pay later." />
      <Tabs<Tab> label="Pay later records" value={tab} onChange={(t) => set({ tab: t === 'requests' ? null : t, q: null, page: null, sort: null, dir: null })} items={[{ key: 'requests', label: 'Requests' }, { key: 'unpaid', label: 'Waiting for payment' }, { key: 'credits', label: 'Monthly meal credits' }]} />
      {tab === 'requests' && <List<Req> key="r" name="credit-requests" columns={REQ} sort="created_at" search="Customer, phone or order number" rowKey={(o) => o.id} href={(o) => `/orders/view/?id=${o.id}`} empty="No requests waiting" load={orders('requests')} actions={(o) => <><Button small onClick={() => void decide(o, false)}>Decline</Button><Button small look="primary" onClick={() => void decide(o, true)}>Approve</Button></>} />}
      {tab === 'unpaid' && <List<Req> key="u" name="credit-unpaid" columns={REQ} sort="created_at" search="Customer, phone or order number" file="pay-later-unpaid" rowKey={(o) => o.id} href={(o) => `/orders/view/?id=${o.id}`} empty="Nobody owes a pay later order" load={orders('unpaid')} actions={(o) => <Button small onClick={() => setSettle(o)}>Record payment</Button>} />}
      {tab === 'credits' && <List<Credit> key="c" name="monthly-credits" columns={CREDIT} sort="year" search="Customer or phone" file="meal-credits" rowKey={(c) => c.id} href={(c) => `/customers/view/?id=${c.user_id}`} empty="No monthly meal credits"
        load={async ({ search, sort, up, from, to }) => {
          let q = db.from('monthly_credits').select('id, user_id, month, year, total_credits, used_credits, remaining_credits, session_type, is_held, person:profiles!user_id(full_name), plan:plans!plan_id(name)', { count: 'exact' });
          if (search) { const s = await ownerFilter(search, 'user_id', null); if (!s) return null; q = q.or(s); }
          return q.order(sort, { ascending: up }).order('month', { ascending: up }).order('id').range(from, to);
        }}
        actions={(c) => <><Button small onClick={() => setAdjust(c)}>Change</Button><Button small onClick={() => void run(async () => { await write(db.from('monthly_credits').update({ is_held: !c.is_held, updated_at: new Date().toISOString() }).eq('id', c.id)); await audit('MEAL_CREDITS_HOLD', 'monthly_credit', c.id, { held: !c.is_held }); }, c.is_held ? 'Credits are in use again.' : 'Credits put on hold.')}>{c.is_held ? 'Resume' : 'Hold'}</Button></>} />}
      {settle && <FormDialog title="Record payment" onClose={() => setSettle(null)} submit={`Record ${money(settle.amount)}`} done="Payment recorded. The order is paid." note={<Note>{settle.person?.full_name} owes {money(settle.amount)} for order {ref(settle.id)}. Record this only after you have received the full amount.</Note>}
        fields={[{ name: 'mode', label: 'Paid by', type: 'select', required: true, options: ['cash', 'upi', 'bank'].map((v) => ({ value: v, label: v === 'upi' ? 'UPI' : titled(v) })) }, { name: 'reference', label: 'Reference', maxLength: 80 }]}
        onSubmit={(v) => rpc('admin_settle_pay_later_order', { p_order_id: settle.id, p_paid_amount: Number(settle.amount), p_payment_mode: v.mode, p_reference: v.reference })} />}
      {adjust && <FormDialog title="Change meal credits" onClose={() => setAdjust(null)} submit="Save change" done="Meal credits changed." note={<Note>{adjust.person?.full_name} has {adjust.remaining_credits} left this month.</Note>}
        fields={[{ name: 'by', label: 'Add or remove', type: 'number', whole: true, required: true, min: -adjust.remaining_credits, max: 100, help: 'For example 2 to add, or -2 to remove.', check: (v) => (Number(v) === 0 ? 'Enter a number other than 0.' : null) }, { name: 'reason', label: 'Reason', required: true, minLength: 3, maxLength: 200 }]}
        onSubmit={async (v) => { await rpc('admin_adjust_monthly_credits', { target_credit_id: adjust.id, adjustment: v.by }); await audit('MEAL_CREDITS_CHANGED', 'monthly_credit', adjust.id, { by: v.by, reason: v.reason }); }} />}
    </>
  );
}
