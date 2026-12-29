'use client';
import { useQuery } from '@tanstack/react-query';
import { useState } from 'react';
import { clean, db, get } from '@/lib/db';
import { dateTime, dayEnd, dayStart, ref, titled } from '@/lib/format';
import type { Person } from '@/features/shared';
import { Facts, PageHead } from '@/ui/controls';
import { List, type Column } from '@/ui/list';
import { Dialog } from '@/ui/overlay';

interface Row { id: string; action: string; entity_type: string | null; entity_id: string | null; details: unknown; created_at: string; by: Person | null }
const text = (v: unknown): string => (v == null ? '–' : typeof v === 'object' ? Object.entries(v).map(([k, x]) => `${Array.isArray(v) ? '' : `${titled(k)}: `}${text(x)}`).join(', ') : typeof v === 'boolean' ? (v ? 'Yes' : 'No') : String(v));
const COLUMNS: Column<Row>[] = [
  { key: 'a', label: 'What', cell: (r) => titled(r.action), csv: (r) => r.action }, { key: 'b', label: 'Who', cell: (r) => r.by?.full_name ?? 'System', csv: (r) => r.by?.full_name }, { key: 'e', label: 'Record', cell: (r) => `${titled(r.entity_type ?? '–')} ${r.entity_id ? ref(r.entity_id) : ''}`, csv: (r) => `${r.entity_type} ${r.entity_id ?? ''}` },
  { key: 'd', label: 'Details', cell: (r) => { const t = text(r.details); return t.length > 80 ? `${t.slice(0, 80)}…` : t; }, csv: (r) => text(r.details), minor: true }, { key: 't', label: 'When', cell: (r) => dateTime(r.created_at), csv: (r) => r.created_at, sort: 'created_at' },
];
export default function Activity() {
  const [open, setOpen] = useState<Row | null>(null);
  const admins = useQuery({ queryKey: ['options', 'admins'], queryFn: async () => (await get<{ id: string; full_name: string }[]>(db.from('profiles').select('id, full_name').eq('role', 'admin').order('full_name'))).map((a) => ({ value: a.id, label: a.full_name })) }).data ?? [];
  return (
    <>
      <PageHead title="Activity log" sub="Every change made by admins and kitchens. It cannot be edited here." />
      <List<Row> name="activity" columns={COLUMNS} sort="created_at" search="Action, for example refund" file="activity" size={50} rowKey={(r) => r.id} onOpen={setOpen} empty="No activity yet" filters={[{ key: 'by', label: 'Who', options: admins }, { key: 'from', label: 'From', type: 'date' }, { key: 'to', label: 'Until', type: 'date' }]}
        load={({ search, filters: f, sort, up, from, to }) => {
          let q = db.from('audit_logs').select('id, action, entity_type, entity_id, details, created_at, by:profiles!admin_id(full_name)', { count: 'exact' });
          const s = clean(search).replace(/ /g, '_');
          if (s) q = q.or(`action.ilike.%${s}%,entity_type.ilike.%${s}%`);
          if (f.by) q = q.eq('admin_id', f.by);
          if (f.from) q = q.gte('created_at', dayStart(f.from));
          if (f.to) q = q.lte('created_at', dayEnd(f.to));
          return q.order(sort, { ascending: up }).order('id').range(from, to);
        }} />
      {open && <Dialog title={titled(open.action)} side onClose={() => setOpen(null)}><div className="dialog-body"><Facts items={[['Who', open.by?.full_name ?? 'System'], ['When', dateTime(open.created_at)], ['Record', `${titled(open.entity_type ?? '–')} ${open.entity_id ?? ''}`], ...(open.details && typeof open.details === 'object' ? Object.entries(open.details).map(([k, v]) => [titled(k), text(v)] as [string, string]) : [['Details', text(open.details)] as [string, string]])]} /></div></Dialog>}
    </>
  );
}
