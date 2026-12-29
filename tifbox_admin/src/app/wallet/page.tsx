'use client';
import { Wallet as WalletIcon } from 'lucide-react';
import { useState } from 'react';
import { db } from '@/lib/db';
import { dateTime, dayEnd, dayStart, money, phone } from '@/lib/format';
import { ownerFilter, type Person } from '@/features/shared';
import { PickCustomer, WalletDialog, type WalletPerson } from '@/features/wallet';
import { Button, PageHead } from '@/ui/controls';
import { List, Two, type Column } from '@/ui/list';

interface Row { id: string; user_id: string; amount: number; type: string; reason: string | null; created_at: string; person: Person | null }
const signed = (t: Row) => (t.type === 'debit' ? -1 : 1) * Number(t.amount);
const COLUMNS: Column<Row>[] = [
  { key: 'w', label: 'Customer', cell: (t) => <Two a={t.person?.full_name ?? 'Removed account'} b={phone(t.person?.phone)} />, csv: (t) => t.person?.full_name }, { key: 'r', label: 'Reason', cell: (t) => t.reason ?? '–', csv: (t) => t.reason },
  { key: 'd', label: 'When', cell: (t) => dateTime(t.created_at), csv: (t) => t.created_at, sort: 'created_at' }, { key: 'a', label: 'Amount', right: true, cell: (t) => <b>{signed(t) > 0 && '+'}{money(signed(t))}</b>, csv: signed, sort: 'amount' },
];
export default function WalletPage() {
  const [who, setWho] = useState<WalletPerson | 'pick' | null>(null);
  return (
    <>
      <PageHead title="Wallet" sub="Money added to and used from customer wallets."><Button look="primary" icon={WalletIcon} onClick={() => setWho('pick')}>Change a wallet</Button></PageHead>
      <List<Row> name="wallet" columns={COLUMNS} sort="created_at" search="Customer or phone" file="wallet" rowKey={(t) => t.id} href={(t) => `/customers/view/?id=${t.user_id}&tab=wallet`} empty="No wallet activity yet"
        filters={[{ key: 'type', label: 'Type', options: [{ value: 'credit', label: 'Added' }, { value: 'debit', label: 'Used' }] }, { key: 'from', label: 'From', type: 'date' }, { key: 'to', label: 'Until', type: 'date' }]}
        load={async ({ search, filters: f, sort, up, from, to }) => {
          let q = db.from('wallet_transactions').select('id, user_id, amount, type, reason, created_at, person:profiles!user_id(full_name, phone)', { count: 'exact' });
          if (search) { const s = await ownerFilter(search, 'user_id', null); if (!s) return null; q = q.or(s); }
          if (f.type) q = q.eq('type', f.type);
          if (f.from) q = q.gte('created_at', dayStart(f.from));
          if (f.to) q = q.lte('created_at', dayEnd(f.to));
          return q.order(sort, { ascending: up }).order('id').range(from, to);
        }} />
      {who === 'pick' && <PickCustomer onPick={setWho} onClose={() => setWho(null)} />}
      {who && who !== 'pick' && <WalletDialog person={who} onClose={() => setWho(null)} />}
    </>
  );
}
