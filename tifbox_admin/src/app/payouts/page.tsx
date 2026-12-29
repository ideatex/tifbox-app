'use client';
import { Plus } from 'lucide-react';
import { useState } from 'react';
import { clean, db } from '@/lib/db';
import { date, money } from '@/lib/format';
import { PayoutDialog } from '@/features/payout';
import { useKitchens, type Named, type Person } from '@/features/shared';
import { Button, PageHead } from '@/ui/controls';
import { List, type Column } from '@/ui/list';

interface Row { id: string; vendor_id: string; amount: number; payment_date: string; reference_id: string | null; notes: string | null; kitchen: Named | null; by: Person | null }
const COLUMNS: Column<Row>[] = [
  { key: 'k', label: 'Kitchen', cell: (p) => p.kitchen?.name ?? 'Removed kitchen', csv: (p) => p.kitchen?.name }, { key: 'd', label: 'Paid on', cell: (p) => date(p.payment_date), csv: (p) => p.payment_date, sort: 'payment_date' },
  { key: 'r', label: 'Reference', cell: (p) => p.reference_id ?? '–', csv: (p) => p.reference_id }, { key: 'n', label: 'Note', cell: (p) => p.notes ?? '–', csv: (p) => p.notes }, { key: 'b', label: 'Recorded by', cell: (p) => p.by?.full_name ?? '–', csv: (p) => p.by?.full_name }, { key: 'a', label: 'Amount', right: true, cell: (p) => <b>{money(p.amount)}</b>, csv: (p) => Number(p.amount), sort: 'amount' },
];
export default function Payouts() {
  const kitchens = useKitchens();
  const [add, setAdd] = useState(false);
  return (
    <>
      <PageHead title="Kitchen payouts" sub="Money you have paid to kitchens. To see what each kitchen earned, open Reports, then Kitchens."><Button look="primary" icon={Plus} onClick={() => setAdd(true)}>Record payout</Button></PageHead>
      <List<Row> name="payouts" columns={COLUMNS} sort="payment_date" search="Reference or note" file="payouts" rowKey={(p) => p.id} href={(p) => `/kitchens/view/?id=${p.vendor_id}&tab=payouts`} empty="No payouts recorded"
        filters={[{ key: 'kitchen', label: 'Kitchen', options: kitchens }, { key: 'from', label: 'From', type: 'date' }, { key: 'to', label: 'Until', type: 'date' }]}
        load={({ search, filters: f, sort, up, from, to }) => {
          let q = db.from('vendor_payouts').select('id, vendor_id, amount, payment_date, reference_id, notes, kitchen:vendors!vendor_id(name), by:profiles!created_by(full_name)', { count: 'exact' });
          const s = clean(search);
          if (s) q = q.or(`reference_id.ilike.%${s}%,notes.ilike.%${s}%`);
          if (f.kitchen) q = q.eq('vendor_id', f.kitchen);
          if (f.from) q = q.gte('payment_date', f.from);
          if (f.to) q = q.lte('payment_date', f.to);
          return q.order(sort, { ascending: up }).order('id').range(from, to);
        }} />
      {add && <PayoutDialog onClose={() => setAdd(false)} />}
    </>
  );
}
