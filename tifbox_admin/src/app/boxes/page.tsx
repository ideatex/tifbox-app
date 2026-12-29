'use client';
import { useState } from 'react';
import { audit, currentAdminId, db, write } from '@/lib/db';
import { date, plural } from '@/lib/format';
import { useRiders, type Person } from '@/features/shared';
import { Badge, Button, PageHead } from '@/ui/controls';
import { FormDialog } from '@/ui/form';
import { List, type Column } from '@/ui/list';

interface Row { id: string; date: string; slot: string; received_count: number | null; returned_count: number | null; status: string; kitchen: { business_name: string } | null; rider: Person | null }
const STATUS = [{ value: 'open', label: 'Open' }, { value: 'received_confirmed', label: 'Received' }, { value: 'return_pending', label: 'Return waiting' }, { value: 'closed', label: 'Closed' }];
const label = (v: string) => STATUS.find((s) => s.value === v)?.label ?? v;
const out = (r: Row) => (r.received_count ?? 0) - (r.returned_count ?? 0);
const COLUMNS: Column<Row>[] = [
  { key: 'day', label: 'Day', cell: (r) => `${date(r.date)}, ${r.slot === 'morning' ? 'lunch' : 'dinner'}`, csv: (r) => `${r.date} ${r.slot}`, sort: 'date' },
  { key: 'k', label: 'Kitchen', cell: (r) => r.kitchen?.business_name ?? '–', csv: (r) => r.kitchen?.business_name }, { key: 'r', label: 'Rider', cell: (r) => r.rider?.full_name ?? '–', csv: (r) => r.rider?.full_name },
  { key: 'in', label: 'Taken', right: true, cell: (r) => r.received_count ?? 0, csv: (r) => r.received_count, sort: 'received_count' }, { key: 'back', label: 'Returned', right: true, cell: (r) => r.returned_count ?? 0, csv: (r) => r.returned_count, sort: 'returned_count' },
  { key: 'miss', label: 'Still out', right: true, cell: (r) => (out(r) > 0 ? <b>{out(r)}</b> : 0), csv: out },
  { key: 's', label: 'Status', cell: (r) => <Badge tone={r.status === 'closed' ? 'neutral' : r.status === 'return_pending' ? 'warn' : 'info'}>{label(r.status)}</Badge>, csv: (r) => label(r.status) },
];
export default function Boxes() {
  const riders = useRiders();
  const [edit, setEdit] = useState<Row | null>(null);
  return (
    <>
      <PageHead title="Tiffin boxes" sub="How many boxes riders took from each kitchen, and how many came back." />
      <List<Row> name="boxes" columns={COLUMNS} sort="date" file="tiffin-boxes" rowKey={(r) => r.id} empty="No box records yet" emptyHelp="Kitchens and riders record boxes in their own panels."
        filters={[{ key: 'status', label: 'Status', options: STATUS }, { key: 'rider', label: 'Rider', options: riders }, { key: 'from', label: 'From', type: 'date' }, { key: 'to', label: 'Until', type: 'date' }]}
        load={({ filters: f, sort, up, from, to }) => {
          let q = db.from('tiffin_handovers').select('id, date, slot, received_count, returned_count, status, kitchen:vendors!vendor_id(business_name), rider:profiles!delivery_partner_id(full_name)', { count: 'exact' });
          if (f.status) q = q.eq('status', f.status);
          if (f.rider) q = q.eq('delivery_partner_id', f.rider);
          if (f.from) q = q.gte('date', f.from);
          if (f.to) q = q.lte('date', f.to);
          return q.order(sort, { ascending: up }).order('id').range(from, to);
        }} actions={(r) => <Button small onClick={() => setEdit(r)}>Correct</Button>} />
      {edit && <FormDialog title="Correct box count" onClose={() => setEdit(null)} submit="Save" done="Box record saved." initial={{ ...edit }} note={<p className="ask-body">{edit.kitchen?.business_name} and {edit.rider?.full_name}: {plural(Math.max(out(edit), 0), 'box', 'boxes')} still out.</p>}
        fields={[{ name: 'received_count', label: 'Taken', type: 'number', whole: true, min: 0, max: 5000, required: true, half: true }, { name: 'returned_count', label: 'Returned', type: 'number', whole: true, min: 0, required: true, half: true, check: (v, all) => (Number(v) > Number(all.received_count) ? 'More boxes than were taken.' : null) }, { name: 'status', label: 'Status', type: 'select', required: true, options: STATUS }, { name: 'reason', label: 'Reason for the change', required: true, minLength: 3, maxLength: 200 }]}
        onSubmit={async ({ reason, ...v }) => { await write(db.from('tiffin_handovers').update({ ...v, updated_by: currentAdminId(), updated_at: new Date().toISOString() }).eq('id', edit.id)); await audit('BOX_COUNT_CORRECTED', 'tiffin_handover', edit.id, { reason, from: [edit.received_count, edit.returned_count], to: [v.received_count, v.returned_count] }); }} />}
    </>
  );
}
