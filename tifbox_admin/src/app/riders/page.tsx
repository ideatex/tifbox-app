'use client';
import { UserPlus } from 'lucide-react';
import { useRouter } from 'next/navigation';
import { useState } from 'react';
import { clean, db, personSearch } from '@/lib/db';
import { phone } from '@/lib/format';
import { PASSWORD, createPerson } from '@/features/people';
import { RIDER_START, riderPayload, useRiderFields } from '@/features/rider-form';
import { Badge, Button, PageHead } from '@/ui/controls';
import { FormDialog } from '@/ui/form';
import { List, Two, type Column } from '@/ui/list';

interface Row { id: string; full_name: string; phone: string | null; status: string | null; is_on_duty: boolean | null; max_active_orders: number | null; assigned_areas: string[] | null; delivery_details: { vehicle_type?: string } | null }
const COLUMNS: Column<Row>[] = [
  { key: 'who', label: 'Rider', cell: (r) => <Two a={r.full_name} b={phone(r.phone)} />, csv: (r) => r.full_name, sort: 'full_name' },
  { key: 'vehicle', label: 'Vehicle', cell: (r) => r.delivery_details?.vehicle_type ?? '–', csv: (r) => r.delivery_details?.vehicle_type },
  { key: 'areas', label: 'Areas', cell: (r) => (r.assigned_areas?.length ? r.assigned_areas.join(', ') : 'Any'), csv: (r) => r.assigned_areas?.join(', ') },
  { key: 'max', label: 'Orders at once', right: true, cell: (r) => r.max_active_orders ?? '–', csv: (r) => r.max_active_orders },
  { key: 'duty', label: 'Duty', cell: (r) => (r.status === 'blocked' ? <Badge tone="bad">Blocked</Badge> : r.is_on_duty ? <Badge tone="good">On duty</Badge> : <Badge>Off duty</Badge>), csv: (r) => (r.status === 'blocked' ? 'Blocked' : r.is_on_duty ? 'On duty' : 'Off duty') },
];
export default function Riders() {
  const [adding, setAdding] = useState(false);
  const router = useRouter(), fields = useRiderFields();
  return (
    <>
      <PageHead title="Riders"><Button look="primary" icon={UserPlus} onClick={() => setAdding(true)}>Add rider</Button></PageHead>
      <List<Row> name="riders" columns={COLUMNS} sort="full_name" up search="Name or phone" file="riders" rowKey={(r) => r.id} href={(r) => `/riders/view/?id=${r.id}`} empty="No riders yet"
        filters={[{ key: 'duty', label: 'Duty', options: [{ value: 'on', label: 'On duty' }, { value: 'off', label: 'Off duty' }] }, { key: 'status', label: 'Account', options: [{ value: 'active', label: 'Active' }, { value: 'blocked', label: 'Blocked' }] }]}
        load={({ search, filters: f, sort, up, from, to }) => {
          let q = db.from('profiles').select('id, full_name, phone, status, is_on_duty, max_active_orders, assigned_areas, delivery_details', { count: 'exact' }).eq('role', 'delivery');
          if (clean(search)) q = q.or(personSearch(search));
          if (f.duty === 'on') q = q.eq('is_on_duty', true);
          if (f.duty === 'off') q = q.not('is_on_duty', 'is', true);
          if (f.status) q = q.eq('status', f.status);
          return q.order(sort, { ascending: up }).order('id').range(from, to);
        }} />
      {adding && <FormDialog wide title="Add a rider" onClose={() => setAdding(false)} submit="Add rider" done="Rider added." initial={RIDER_START}
        fields={[...fields, { name: 'h', label: 'Sign-in for the rider app', type: 'heading' }, { name: 'email', label: 'Email', type: 'email', required: true }, PASSWORD]}
        onSubmit={async (v) => { const id = await createPerson('delivery', v, { ...riderPayload(v, {}), is_active: true }); router.push(`/riders/view/?id=${id}`); }} />}
    </>
  );
}
