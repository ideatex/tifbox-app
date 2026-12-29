'use client';
import { useQuery } from '@tanstack/react-query';
import { Check, SearchX } from 'lucide-react';
import Link from 'next/link';
import { useState } from 'react';
import { AppError, db, get, rpc } from '@/lib/db';
import { dateTime, money, phone, ref } from '@/lib/format';
import { ownerFilter, type Named, type Person } from './shared';
import { Badge, Button, Card, Facts, Load, Note } from '@/ui/controls';
import { FormDialog } from '@/ui/form';
import { List, Two, type Column } from '@/ui/list';
import { Dialog, useShell } from '@/ui/overlay';

export interface UpiPayment { id: string; order_id: string; amount: number; status: string; reference: string | null; proof_path: string | null; note: string | null; created_at: string; reviewed_at: string | null; person: Person | null; kitchen: Named | null; by: Person | null }
const COLUMNS = 'id, order_id, amount, status, reference, proof_path, note, created_at, reviewed_at, person:profiles!user_id(full_name, phone), kitchen:vendors!vendor_id(name), by:profiles!reviewed_by(full_name)';

/** The file is private, so it is fetched with the admin's own sign-in and never has a public address. */
function Proof({ path }: { path: string }) {
  const q = useQuery({ queryKey: ['proof', path], staleTime: Infinity, queryFn: async () => {
    const { data, error } = await db.storage.from('payment-proofs').download(path);
    if (error || !data) throw new AppError('The screenshot could not be opened.');
    // A data address, because the page's security rules allow no other kind of private picture.
    return new Promise<string>((done, fail) => { const r = new FileReader(); r.onload = () => done(String(r.result)); r.onerror = () => fail(new AppError('The screenshot could not be opened.')); r.readAsDataURL(data); });
  } });
  // eslint-disable-next-line @next/next/no-img-element
  return <Load q={q} rows={4}>{(url) => <img src={url} alt="Payment screenshot" style={{ maxWidth: '100%', borderRadius: 12 }} />}</Load>;
}

export function ReviewUpi({ payment: p, onClose }: { payment: UpiPayment; onClose: () => void }) {
  const { ask, run } = useShell();
  const answer = async (received: boolean) => {
    const why = await ask(received
      ? { title: `Has ${money(p.amount)} arrived?`, body: `Ask ${p.kitchen?.name ?? 'the kitchen'} to look in its bank or UPI app for number ${p.reference}. A screenshot alone is no proof. This cannot be undone.`, action: 'Yes, it arrived' }
      : { title: 'Payment not found?', body: 'The customer is told and can send it again.', action: 'Not found', danger: true, reason: 'Reason for the customer' });
    if (why === null) return;
    if (await run(() => rpc('kitchen_review_payment', { p_payment_id: p.id, p_received: received, p_reason: why || null }), received ? 'Payment confirmed. The kitchen can accept the order.' : 'The customer was told.')) onClose();
  };
  return (
    <Dialog title={`UPI payment for ${ref(p.order_id)}`} side onClose={onClose}>
      <div className="dialog-body stack">
        <Facts items={[['Amount', <b key="a">{money(p.amount)}</b>], ['UPI number', p.reference], ['Customer', p.person?.full_name], ['Phone', phone(p.person?.phone)], ['Paid to', p.kitchen?.name], ['Sent', dateTime(p.created_at)]]} />
        {p.status === 'submitted' && <Note tone="warn">The kitchen normally answers this in its own app. Confirm it here only after the kitchen has seen the money.</Note>}
        {p.status === 'submitted' && <div className="page-actions"><Button look="primary" icon={Check} onClick={() => void answer(true)}>Received</Button><Button icon={SearchX} onClick={() => void answer(false)}>Not found</Button><Link className="btn btn-plain" href={`/orders/view/?id=${p.order_id}`}>Open the order</Link></div>}
        {p.proof_path && <Proof path={p.proof_path} />}
      </div>
    </Dialog>
  );
}

const TO_CHECK: Column<UpiPayment>[] = [
  { key: 'o', label: 'Order', cell: (p) => <Two a={ref(p.order_id)} b={dateTime(p.created_at)} />, csv: (p) => ref(p.order_id), sort: 'created_at' },
  { key: 'c', label: 'Customer', cell: (p) => <Two a={p.person?.full_name ?? 'Removed account'} b={phone(p.person?.phone)} />, csv: (p) => p.person?.full_name },
  { key: 'k', label: 'Paid to', cell: (p) => p.kitchen?.name ?? '–', csv: (p) => p.kitchen?.name }, { key: 'r', label: 'UPI number', cell: (p) => p.reference ?? '–', csv: (p) => p.reference },
  { key: 'a', label: 'Amount', right: true, cell: (p) => <b>{money(p.amount)}</b>, csv: (p) => Number(p.amount), sort: 'amount' },
];
export function UpiToCheck() {
  const [open, setOpen] = useState<UpiPayment | null>(null);
  return (
    <>
      <List<UpiPayment> key="upi" name="upi" columns={TO_CHECK} sort="created_at" up search="Customer, phone or order number" rowKey={(p) => p.id} onOpen={setOpen} empty="No UPI payments to check"
        load={async ({ search, sort, up, from, to }) => {
          let q = db.from('payments').select(COLUMNS, { count: 'exact' }).eq('status', 'submitted');
          if (search) { const s = await ownerFilter(search, 'user_id', 'order_id'); if (!s) return null; q = q.or(s); }
          return q.order(sort, { ascending: up }).order('id').range(from, to);
        }} />
      {open && <ReviewUpi payment={open} onClose={() => setOpen(null)} />}
    </>
  );
}

export const useUpiPayments = (order: string, on: boolean) => useQuery({ queryKey: ['order-upi', order], enabled: on, refetchInterval: 60_000, queryFn: () => get<UpiPayment[]>(db.from('payments').select(COLUMNS).eq('order_id', order).neq('status', 'refunded').order('created_at', { ascending: false })) });
/** Everything the customer sent for one order, newest first. */
export function UpiState({ q, paid, ended }: { q: ReturnType<typeof useUpiPayments>; paid: boolean; ended: boolean }) {
  const [open, setOpen] = useState<UpiPayment | null>(null);
  return (
    <>
      <Load q={q} rows={2}>{(rows) => (
        <div className="stack" style={{ marginTop: 14 }}>
          {!rows.length && !paid && !ended && <Note>The customer has not paid yet. The kitchen can accept the order after the payment. Without one, the order ends at the cut-off.</Note>}
          {rows.map((p) => <div key={p.id} className="page-actions" style={{ justifyContent: 'space-between' }}><Two a={<>{p.reference} <Badge tone={p.status === 'captured' ? 'good' : p.status === 'failed' ? 'bad' : 'warn'}>{p.status === 'captured' ? 'Received' : p.status === 'failed' ? 'Not found' : 'To check'}</Badge></>} b={[dateTime(p.created_at), p.note, p.by?.full_name && `answered by ${p.by.full_name}`].filter(Boolean).join(', ')} /><Button small onClick={() => setOpen(p)}>{p.status === 'submitted' ? 'Check' : 'See'}</Button></div>)}
        </div>
      )}</Load>
      {open && <ReviewUpi payment={open} onClose={() => setOpen(null)} />}
    </>
  );
}

/** The UPI ID customers pay to. The kitchen can also set it in its own app. */
export function KitchenUpi({ id, name }: { id: string; name: string }) {
  const [edit, setEdit] = useState(false);
  const q = useQuery({ queryKey: ['kitchen-upi', id], queryFn: () => rpc<{ upi_id: string | null; upi_name: string | null }>('kitchen_upi', { p_vendor_id: id }) });
  return (
    <Card title="UPI payments from customers" action={<Button small onClick={() => setEdit(true)} disabled={!q.data}>Change UPI ID</Button>}>
      <Load q={q} rows={2}>{(u) => (u.upi_id ? <Facts items={[['UPI ID', u.upi_id], ['Name on the account', u.upi_name]]} /> : <p className="muted">No UPI ID, so customers of this kitchen pay in cash.</p>)}</Load>
      {edit && <FormDialog title="UPI ID for customers" onClose={() => setEdit(false)} submit="Save" done="Saved. New payments go to this ID." initial={{ upi_id: q.data?.upi_id, upi_name: q.data?.upi_name ?? name }}
        note={<Note tone="warn">Customers send their money to this ID. Check it with the kitchen, letter by letter. Leave it empty to switch UPI off for this kitchen.</Note>}
        fields={[{ name: 'upi_id', label: 'UPI ID', maxLength: 97, check: (v) => (/^[a-z0-9._-]{2,64}@[a-z][a-z0-9]{1,31}$/i.test(String(v)) ? null : 'Enter a valid UPI ID, such as name@bank.') }, { name: 'upi_name', label: 'Name on the account', required: true, minLength: 2, maxLength: 60 }]}
        onSubmit={(v) => rpc('kitchen_save_upi', { p_upi_id: v.upi_id, p_upi_name: v.upi_name, p_vendor_id: id })} />}
    </Card>
  );
}
