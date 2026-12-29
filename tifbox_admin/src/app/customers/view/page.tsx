'use client';
import { useQuery } from '@tanstack/react-query';
import { Ban, Gift, MessageSquare, Pencil, Phone, Plus, UserX, Wallet } from 'lucide-react';
import Link from 'next/link';
import { useState } from 'react';
import { audit, db, get, rpc, write } from '@/lib/db';
import { addDays, date, dateTime, dayOf, money, phone, plural, ref, titled, today } from '@/lib/format';
import { SLOT_OPTIONS } from '@/lib/status';
import { AddressDialog, useAddresses, type Address } from '@/features/addresses';
import { useAddedBy, useBlock } from '@/features/people';
import { MapLink, OrderStatus, PayStatus, isId, placeText, useId2, useKitchens, usePlans, useRiders, type Named } from '@/features/shared';
import { WalletDialog } from '@/features/wallet';
import { Badge, Button, Card, Empty, Facts, Load, Note, PageHead, Stars, Tabs } from '@/ui/controls';
import { FormDialog } from '@/ui/form';
import { Table, Two, useParams2 } from '@/ui/list';
import { useShell } from '@/ui/overlay';

interface Profile { id: string; full_name: string; phone: string | null; email: string | null; role: string; status: string | null; blocked_reason: string | null; wallet_balance: number | null; created_at: string; last_login_at: string | null; dietary_preferences: string | null; spice_level: string | null; allergens: string[] | null; referral_code: string | null }
type Open = 'edit' | 'wallet' | 'gift' | 'credit' | 'settle' | 'message' | 'phone' | null;
export default function Customer() {
  const id = useId2(), ok = isId(id);
  const { get: param, set } = useParams2();
  const tab = param('tab') || 'orders';
  const block = useBlock(), addedBy = useAddedBy(id);
  const plans = usePlans(), kitchens = useKitchens(), riders = useRiders();
  const { ask, run } = useShell();
  const [open, setOpen] = useState<Open>(null);
  const q = useQuery({ queryKey: ['person', id], enabled: ok, queryFn: () => get<Profile | null>(db.from('profiles').select('id, full_name, phone, email, role, status, blocked_reason, wallet_balance, created_at, last_login_at, dietary_preferences, spice_level, allergens, referral_code').eq('id', id).maybeSingle()) });
  const credit = useQuery({ queryKey: ['person-credit', id], enabled: ok, queryFn: async () => {
    const [m, y] = [Number(today().slice(5, 7)), Number(today().slice(0, 4))];
    const [s, month, meals] = await Promise.all([
      get<{ is_enabled: boolean; monthly_limit: number } | null>(db.from('user_credit_settings').select('is_enabled, monthly_limit').eq('user_id', id).maybeSingle()),
      get<{ used_credits: number; available_credits: number } | null>(db.from('user_monthly_pay_later_credits').select('used_credits, available_credits').eq('user_id', id).eq('month', m).eq('year', y).maybeSingle()),
      get<{ outstanding_amount: number | null; total_granted_meals: number | null } | null>(db.from('user_credits').select('outstanding_amount, total_granted_meals').eq('user_id', id).maybeSingle()),
    ]);
    return { s, month, meals };
  } });
  if (!ok) return <Empty title="No customer chosen"><Link href="/customers/">See all customers</Link></Empty>;
  return (
    <Load q={q} rows={8}>{(p) => {
      if (!p) return <Empty title="This customer does not exist"><Link href="/customers/">See all customers</Link></Empty>;
      const close = () => setOpen(null), gone = p.status === 'deleted';
      const owed = Math.round(Number(credit.data?.meals?.outstanding_amount ?? 0) * 100) / 100; // prices per meal can be thirds of a rupee
      const shut = async () => {
        const reason = await ask({ title: `Close the account of ${p.full_name}?`, body: 'This cannot be undone. Their name, contact details, addresses and messages are removed and they can no longer sign in. Orders and payments stay for your accounts. It is refused while meals are planned, money is due or the wallet is not empty.', action: 'Close account for good', danger: true, reason: 'Reason' });
        if (reason) await run(() => rpc('admin_close_account', { p_user_id: id, p_reason: reason }), 'Account closed.');
      };
      return (
        <>
          <PageHead back={{ href: '/customers/', label: 'Customers' }} title={p.full_name} sub={<>{p.status === 'blocked' ? <Badge tone="bad">Blocked</Badge> : gone ? <Badge>Closed</Badge> : <Badge tone="good">Active</Badge>}<span>Joined {date(p.created_at)}</span></>}>
            {!gone && <><Button icon={MessageSquare} onClick={() => setOpen('message')}>Send message</Button>
            <Button icon={Pencil} onClick={() => setOpen('edit')}>Edit</Button>
            <Button icon={Wallet} onClick={() => setOpen('wallet')}>Change wallet</Button>
            <Button icon={Gift} onClick={() => setOpen('gift')}>Give meals</Button></>}
          </PageHead>
          {p.status === 'blocked' && p.blocked_reason && <Note tone="bad">Blocked: {p.blocked_reason}</Note>}
          <div className="cols">
            <div>
              <Tabs label="Customer records" value={tab} onChange={(t) => set({ tab: t === 'orders' ? null : t })} items={[{ key: 'orders', label: 'Orders' }, { key: 'plans', label: 'Plans' }, { key: 'wallet', label: 'Wallet' }, { key: 'addresses', label: 'Addresses' }, { key: 'messages', label: 'Messages' }, { key: 'support', label: 'Support' }, { key: 'reviews', label: 'Reviews' }]} />
              {tab === 'addresses' ? <Addresses id={id} /> : <Records key={tab} id={id} tab={tab} />}
            </div>
            <div className="stack">
              <Card title="Details"><Facts items={[
                ['Phone', p.phone && <a key="p" className="link" href={`tel:+91${p.phone.slice(-10)}`}>{phone(p.phone)}</a>], ['Email', p.email], ['Wallet', money(p.wallet_balance)], ['Food choice', p.dietary_preferences], ['Spice', p.spice_level], ['Allergies', p.allergens?.join(', ')], ['Invite code', p.referral_code], ['Added by', addedBy], ['Last sign in', p.last_login_at ? dateTime(p.last_login_at) : null],
              ]} /></Card>
              <Card title="Pay later" action={!gone && <><Button small onClick={() => setOpen('credit')} disabled={!credit.data}>Change</Button>{owed > 0 && <Button small onClick={() => setOpen('settle')}>Record payment</Button>}</>}>
                <Load q={credit} rows={2}>{(c) => <Facts items={[['Allowed', c.s?.is_enabled ? 'Yes' : 'No'], ['Monthly limit', c.s?.is_enabled ? plural(c.s.monthly_limit, 'order') : null], ['This month', c.month ? `${c.month.used_credits} used, ${c.month.available_credits} left` : null], ['Meals given', c.meals ? `${c.meals.total_granted_meals ?? 0}, ${money(c.meals.outstanding_amount)} still owed` : null]]} />}</Load>
              </Card>
              {!gone && <Card title="Account access"><div className="page-actions">
                <Button small icon={Ban} onClick={() => void block(p)}>{p.status === 'blocked' ? 'Unblock' : 'Block'}</Button>
                <Button small icon={Phone} onClick={() => setOpen('phone')}>Set sign-in number</Button>
                <Button small icon={UserX} onClick={() => void shut()}>Close account</Button>
              </div></Card>}
            </div>
          </div>
          {open === 'edit' && <FormDialog title="Edit customer" onClose={close} submit="Save" done="Saved. The app shows it the next time it loads." initial={{ full_name: p.full_name === 'New User' ? '' : p.full_name, phone: p.phone, dietary_preferences: p.dietary_preferences }}
            fields={[{ name: 'full_name', label: 'Full name', required: true, maxLength: 80 }, { name: 'phone', label: 'Contact number', type: 'tel', required: Boolean(p.phone && !p.email), help: 'Used for deliveries. It does not change how they sign in. Use “Set sign-in number” for that.' }, { name: 'dietary_preferences', label: 'Food choice', maxLength: 60 }]}
            onSubmit={async (v) => { await write(db.from('profiles').update({ ...v, updated_at: new Date().toISOString() }).eq('id', id)); await audit('USER_UPDATED', 'user', id, { full_name: v.full_name, phone: v.phone }); }} />}
          {open === 'wallet' && <WalletDialog person={p} onClose={close} />}
          {open === 'credit' && <FormDialog title="Pay later" onClose={close} submit="Save" done="Pay later setting saved." initial={{ on: credit.data?.s?.is_enabled ?? false, limit: credit.data?.s?.monthly_limit ?? 10 }}
            fields={[{ name: 'on', label: 'Let this customer order now and pay later', type: 'check' }, { name: 'limit', label: 'Orders per month', type: 'number', whole: true, min: 1, max: 100, required: true, show: (v) => v.on }]}
            onSubmit={async (v) => {
              const limit = v.limit ?? credit.data?.s?.monthly_limit ?? 10;
              const { data: me } = await db.auth.getUser();
              await write(db.from('user_credit_settings').upsert({ user_id: id, is_enabled: v.on, monthly_limit: limit, enabled_by: me.user?.id, enabled_at: v.on ? new Date().toISOString() : null, updated_at: new Date().toISOString() }), 'user_id');
              if (v.on) await rpc('allocate_user_monthly_credits', { p_user_id: id });
              await audit('PAY_LATER_SETTING', 'user', id, { enabled: v.on, limit });
            }} />}
          {open === 'gift' && <FormDialog title="Give meals" onClose={close} submit="Give meals" done="Meals planned." initial={{ qty: 1, day: addDays(today(), 1), slot: 'morning' }} wide
            note={<Note>One meal is planned per day from the start date, at the customer&apos;s main address. Days that already have that meal are skipped. The value is added to what the customer owes.</Note>}
            fields={[
              { name: 'kitchen', label: 'Kitchen', type: 'select', required: true, options: kitchens, half: true, help: 'It has to deliver to their main address.' }, { name: 'rider', label: 'Rider', type: 'select', options: riders, half: true, help: 'You can choose one later.' },
              { name: 'plan', label: 'Price taken from plan', type: 'select', required: true, options: plans },
              { name: 'qty', label: 'Number of meals', type: 'number', whole: true, required: true, min: 1, max: 60, half: true }, { name: 'slot', label: 'Meal', type: 'select', required: true, half: true, options: SLOT_OPTIONS },
              { name: 'day', label: 'First day', type: 'date', required: true, check: (v) => (String(v) < today() ? 'Choose today or later.' : null) }, { name: 'note', label: 'Reason', type: 'area', required: true, minLength: 3, maxLength: 300 },
            ]}
            onSubmit={(v) => rpc('admin_give_meals', { p_user_id: id, p_plan_id: v.plan, p_count: v.qty, p_from: v.day, p_slot: v.slot, p_vendor_id: v.kitchen, p_rider: v.rider, p_reason: v.note })} />}
          {open === 'settle' && <FormDialog title="Record payment" onClose={close} submit="Record payment" done="Payment recorded." initial={{ amount: owed, mode: 'cash' }}
            note={<Note>{p.full_name} owes {money(owed)} for meals that were given. Record this only after you have received the money.</Note>}
            fields={[{ name: 'amount', label: 'Amount received', type: 'money', required: true, min: 1, max: owed, half: true }, { name: 'mode', label: 'Paid by', type: 'select', required: true, half: true, options: [{ value: 'cash', label: 'Cash' }, { value: 'upi', label: 'UPI' }, { value: 'bank', label: 'Bank transfer' }] }, { name: 'note', label: 'Reference or note', required: true, minLength: 3, maxLength: 200 }]}
            onSubmit={async (v) => { await rpc('admin_settle_credit', { target_user_id: id, settle_amount: v.amount, payment_mode: v.mode, admin_note: v.note }); await audit('CREDIT_SETTLED', 'user', id, { amount: v.amount, note: v.note }); }} />}
          {open === 'message' && <FormDialog title={`Message to ${p.full_name}`} onClose={close} submit="Send message" done="Message sent. It is in their app now."
            note={<Note>It appears under Notifications in the app. It does not send an SMS, and they cannot answer it there.</Note>}
            fields={[{ name: 'title', label: 'Title', required: true, maxLength: 80 }, { name: 'body', label: 'Message', type: 'area', required: true, maxLength: 500 }]}
            onSubmit={(v) => rpc('admin_message_customer', { p_user_id: id, p_title: v.title, p_body: v.body })} />}
          {open === 'phone' && <FormDialog title="Set sign-in number" onClose={close} submit="Save number" done="Sign-in number saved." initial={{ phone: p.phone }}
            note={<Note tone="warn">They sign in to the app with this number from now on, and it becomes their contact number. Make sure that it is really theirs: whoever has the phone can enter the account.</Note>}
            fields={[{ name: 'phone', label: 'Mobile number', type: 'tel', required: true }]}
            onSubmit={(v) => rpc('admin_set_sign_in_phone', { p_user_id: id, p_phone: v.phone })} />}
        </>
      );
    }}</Load>
  );
}

function Addresses({ id }: { id: string }) {
  const q = useAddresses(id);
  const [edit, setEdit] = useState<Address | 'new' | null>(null);
  return (
    <Card title="Addresses" flush action={<Button small icon={Plus} onClick={() => setEdit('new')}>Add address</Button>}>
      <Load q={q}>{(rows) => rows.length ? <Table rows={rows} rowKey={(a) => a.id} columns={[
        { key: 'a', label: 'Address', cell: (a) => <Two a={`${a.type ?? 'Address'}${a.is_default ? ' (main)' : ''}`} b={placeText(a)} /> },
        { key: 'm', label: 'Map', cell: (a) => (a.latitude ? <MapLink a={a} /> : 'No location') }]} actions={(a) => <Button small onClick={() => setEdit(a)}>Edit</Button>} /> : <Empty title="No saved addresses" />}</Load>
      {edit && <AddressDialog person={id} address={edit === 'new' ? null : edit} first={!q.data?.length} onClose={() => setEdit(null)} />}
    </Card>
  );
}
function Records({ id, tab }: { id: string; tab: string }) {
  // eslint-disable-next-line @typescript-eslint/no-explicit-any
  const q = useQuery<any[]>({ queryKey: ['person-records', id, tab], queryFn: () => {
    if (tab === 'plans') return get(db.from('subscriptions').select('id, status, start_date, expiry_date, total_meals, remaining_meals, order_id, hold_start_date, hold_end_date, plan:plans!plan_id(name)').eq('user_id', id).order('start_date', { ascending: false }).limit(100));
    if (tab === 'wallet') return get(db.from('wallet_transactions').select('id, amount, type, reason, created_at').eq('user_id', id).order('created_at', { ascending: false }).limit(200));
    if (tab === 'messages') return get(db.from('notifications').select('id, title, body, created_at, read_at').eq('user_id', id).order('created_at', { ascending: false }).limit(100));
    if (tab === 'support') return get(db.from('support_tickets').select('id, topic, message, status, created_at').eq('user_id', id).order('created_at', { ascending: false }).limit(100));
    if (tab === 'reviews') return get(db.from('meal_ratings').select('id, rating, feedback, created_at, meal:meals_ledger!meal_id(order_id, kitchen:vendors!vendor_id(name))').eq('user_id', id).order('created_at', { ascending: false }).limit(100));
    return get(db.from('orders').select('id, created_at, amount, status, payment_status, plan:plans!plan_id(name)').eq('user_id', id).order('created_at', { ascending: false }).limit(200));
  } });
  return (
    <Card flush><Load q={q}>{(rows) => {
      if (!rows.length) return <Empty title={{ plans: 'No plans yet', wallet: 'No wallet activity', messages: 'No messages yet', support: 'They have not written to support', reviews: 'No reviews yet' }[tab] ?? 'No orders yet'} />;
      // eslint-disable-next-line @typescript-eslint/no-explicit-any
      const key = (r: any): string => r.id;
      if (tab === 'plans') return <Table rows={rows} rowKey={key} href={(s) => `/orders/view/?id=${s.order_id}`} columns={[
        { key: 'p', label: 'Plan', cell: (s) => (s.plan as Named | null)?.name ?? '–' }, { key: 's', label: 'Started', cell: (s) => date(s.start_date) }, { key: 'e', label: 'Ends', cell: (s) => date(s.expiry_date) }, { key: 'm', label: 'Meals left', right: true, cell: (s) => `${s.remaining_meals} of ${s.total_meals}` },
        { key: 'st', label: 'Status', cell: (s) => (s.status === 'expired' || dayOf(s.expiry_date) < today() ? <Badge>Ended</Badge> : s.hold_end_date >= today() ? <Badge tone="warn">Kitchen on hold</Badge> : s.status === 'paused' ? <Badge tone="warn">Paused</Badge> : <Badge tone="good">Running</Badge>) }]} />;
      if (tab === 'wallet') return <Table rows={rows} rowKey={key} columns={[{ key: 'r', label: 'Reason', cell: (t) => t.reason ?? '–' }, { key: 'd', label: 'When', cell: (t) => dateTime(t.created_at) }, { key: 'a', label: 'Amount', right: true, cell: (t) => (t.type === 'debit' ? `−${money(t.amount)}` : `+${money(t.amount)}`) }]} />;
      if (tab === 'messages') return <Table rows={rows} rowKey={key} columns={[{ key: 't', label: 'Message', cell: (n) => <Two a={n.title} b={n.body} /> }, { key: 'd', label: 'Sent', cell: (n) => dateTime(n.created_at) }, { key: 'r', label: 'Read', cell: (n) => (n.read_at ? dateTime(n.read_at) : 'Not yet') }]} />;
      if (tab === 'support') return <Table rows={rows} rowKey={key} columns={[{ key: 't', label: 'About', cell: (t) => <Two a={titled(t.topic)} b={t.message} /> }, { key: 'd', label: 'Received', cell: (t) => dateTime(t.created_at) }, { key: 's', label: 'Status', cell: (t) => <Badge tone={t.status === 'open' ? 'warn' : t.status === 'closed' ? 'neutral' : 'info'}>{t.status === 'open' ? 'New' : titled(t.status)}</Badge> }]} />;
      if (tab === 'reviews') return <Table rows={rows} rowKey={key} href={(r) => (r.meal?.order_id ? `/orders/view/?id=${r.meal.order_id}` : `/customers/view/?id=${id}&tab=reviews`)} columns={[{ key: 'k', label: 'Kitchen', cell: (r) => r.meal?.kitchen?.name ?? '–' }, { key: 'r', label: 'Rating', cell: (r) => <Stars n={r.rating} /> }, { key: 'f', label: 'Comment', cell: (r) => r.feedback ?? 'No comment' }, { key: 'd', label: 'Written', cell: (r) => date(r.created_at) }]} />;
      return <Table rows={rows} rowKey={key} href={(o) => `/orders/view/?id=${o.id}`} columns={[
        { key: 'o', label: 'Order', cell: (o) => <Two a={ref(o.id)} b={dateTime(o.created_at)} /> }, { key: 'p', label: 'Plan', cell: (o) => (o.plan as Named | null)?.name ?? '–' }, { key: 's', label: 'Status', cell: (o) => <OrderStatus value={o.status} /> }, { key: 'y', label: 'Payment', cell: (o) => <PayStatus value={o.payment_status} /> }, { key: 'a', label: 'Amount', right: true, cell: (o) => money(o.amount) }]} />;
    }}</Load></Card>
  );
}
