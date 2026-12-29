'use client';
import { useQuery } from '@tanstack/react-query';
import { useState } from 'react';
import { clean, db, get, personSearch, rpc } from '@/lib/db';
import { money, phone } from '@/lib/format';
import { FormDialog } from '@/ui/form';
import { Dialog } from '@/ui/overlay';
import { Note } from '@/ui/controls';

export interface WalletPerson { id: string; full_name: string; phone: string | null; wallet_balance: number | null }
export function WalletDialog({ person: p, onClose }: { person: WalletPerson; onClose: () => void }) {
  const balance = Number(p.wallet_balance ?? 0);
  return <FormDialog title="Change wallet" onClose={onClose} submit="Save change" done="Wallet updated. The customer sees it in the app." initial={{ type: 'credit' }}
    note={<Note>{p.full_name} has {money(balance)} in the wallet. They can use it when they order.</Note>}
    fields={[
      { name: 'type', label: 'Change', type: 'select', required: true, half: true, options: [{ value: 'credit', label: 'Add money' }, { value: 'debit', label: 'Take money away' }] },
      { name: 'amount', label: 'Amount', type: 'money', required: true, min: 1, max: 50000, half: true, check: (v, all) => (all.type === 'debit' && Number(v) > balance ? `They only have ${money(balance)}.` : null) },
      { name: 'reason', label: 'Reason', type: 'area', required: true, minLength: 3, maxLength: 200, help: 'The customer gets this in a message in the app.' },
    ]}
    onSubmit={(v) => rpc('admin_adjust_wallet', { p_user_id: p.id, p_amount: v.amount, p_type: v.type, p_reason: v.reason })} />;
}
export function PickCustomer({ onPick, onClose }: { onPick: (p: WalletPerson) => void; onClose: () => void }) {
  const [t, setT] = useState('');
  const term = clean(t);
  const q = useQuery({ queryKey: ['pick', term], enabled: term.length > 1, queryFn: () => get<WalletPerson[]>(db.from('profiles').select('id, full_name, phone, wallet_balance').eq('role', 'customer').or(personSearch(term)).limit(8)) });
  return (
    <Dialog title="Choose a customer" onClose={onClose}>
      <div className="dialog-body stack">
        <label className="field"><span>Name, phone or email</span><input type="search" autoFocus value={t} onChange={(e) => setT(e.target.value)} /></label>
        <div className="todo" aria-live="polite">{q.data?.map((p) => <button key={p.id} type="button" className="btn btn-quiet" style={{ justifyContent: 'space-between' }} onClick={() => onPick(p)}><span>{p.full_name}</span><span className="muted">{phone(p.phone)}</span></button>)}{q.data?.length === 0 && <p className="muted">Nobody matches.</p>}{q.error && <Note tone="bad">{q.error.message}</Note>}</div>
      </div>
    </Dialog>
  );
}
