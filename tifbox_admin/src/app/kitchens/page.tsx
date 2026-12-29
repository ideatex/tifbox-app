'use client';
import { Plus } from 'lucide-react';
import { clean, db, phoneText } from '@/lib/db';
import { date, phone } from '@/lib/format';
import { Badge, ButtonLink, PageHead } from '@/ui/controls';
import { List, Two, type Column } from '@/ui/list';

interface Row { id: string; name: string; contact_name: string; phone: string | null; area: string | null; rating: number | null; rating_count?: number | null; is_active: boolean; is_approved: boolean | null; is_veg: boolean | null; created_at: string }
const state = (v: Row) => (v.is_approved === false ? (v.is_active ? 'Not approved, but on sale' : 'Waiting for approval') : v.is_active ? 'Open' : 'Switched off');
const COLUMNS: Column<Row>[] = [
  { key: 'name', label: 'Kitchen', cell: (v) => <Two a={v.name} b={v.area} />, csv: (v) => v.name, sort: 'name' },
  { key: 'contact', label: 'Contact', cell: (v) => <Two a={v.contact_name} b={phone(v.phone)} />, csv: (v) => `${v.contact_name} ${v.phone ?? ''}` },
  { key: 'food', label: 'Food', cell: (v) => (v.is_veg ? 'Veg' : 'Veg and non-veg'), csv: (v) => (v.is_veg ? 'Veg' : 'Veg and non-veg') },
  { key: 'rating', label: 'Rating', right: true, cell: (v) => (v.rating_count ? `${Number(v.rating).toFixed(1)} (${v.rating_count})` : 'None yet'), csv: (v) => (v.rating_count ? v.rating : null), sort: 'rating' },
  { key: 'since', label: 'Added', cell: (v) => date(v.created_at), csv: (v) => v.created_at, sort: 'created_at' },
  { key: 'state', label: 'Status', cell: (v) => <Badge tone={v.is_approved === false ? 'warn' : v.is_active ? 'good' : 'neutral'}>{state(v)}</Badge>, csv: state },
];
export default function Kitchens() {
  return (
    <>
      <PageHead title="Kitchens"><ButtonLink href="/kitchens/new/" look="primary" icon={Plus}>Add kitchen</ButtonLink></PageHead>
      <List<Row> name="kitchens" columns={COLUMNS} sort="created_at" search="Kitchen, contact, phone or area" file="kitchens" rowKey={(v) => v.id} href={(v) => `/kitchens/view/?id=${v.id}`} empty="No kitchens yet" emptyHelp="Add the first kitchen so that customers can order."
        filters={[{ key: 'state', label: 'Status', options: [{ value: 'open', label: 'Open' }, { value: 'waiting', label: 'Not approved' }, { value: 'off', label: 'Switched off' }] }]}
        load={async ({ search, filters: f, sort, up, from, to }) => {
          let q = db.from('vendors').select(`id, name, contact_name, phone, area, rating, rating_count, is_active, is_approved, is_veg, created_at`, { count: 'exact' }).is('deleted_at', null);
          const s = clean(search);
          if (s) q = q.or(`name.ilike.%${s}%,contact_name.ilike.%${s}%,phone.ilike.%${clean(phoneText(s))}%,area.ilike.%${s}%`);
          if (f.state === 'waiting') q = q.eq('is_approved', false);
          if (f.state === 'open') q = q.eq('is_active', true).not('is_approved', 'is', false);
          if (f.state === 'off') q = q.eq('is_active', false).not('is_approved', 'is', false);
          return q.order(sort, { ascending: up }).order('id').range(from, to);
        }} />
    </>
  );
}
