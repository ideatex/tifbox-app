'use client';
import { useQuery } from '@tanstack/react-query';
import { audit, currentAdminId, db, get, write } from '@/lib/db';
import { dateTime } from '@/lib/format';
import type { Person } from '@/features/shared';
import { Holidays } from '@/features/holidays';
import { Card, Load, PageHead } from '@/ui/controls';
import { Form, type Field, type Values } from '@/ui/form';

const FIELDS: Field[] = [
  { name: 'h1', label: 'Ordering', type: 'heading' },
  { name: 'morningCutoff', label: 'Last time to order lunch for the same day', type: 'time', required: true, half: true, help: 'For every kitchen without a time of its own. Set those on the kitchen, under Outlets.' }, { name: 'eveningCutoff', label: 'Last time to order dinner for the same day', type: 'time', required: true, half: true },
  { name: 'codEnabled', label: 'Accept cash on delivery', type: 'check', half: true, help: 'Customers pay the rider at the door.' }, { name: 'upiEnabled', label: 'Accept UPI', type: 'check', half: true, help: 'Customers pay the kitchen, and the kitchen confirms it. Only for kitchens with a UPI ID.', check: (v, all) => (!v && !all.codEnabled ? 'Keep at least one way to pay. To stop orders, use “Stop taking new orders”.' : null) }, { name: 'maintenanceMode', label: 'Stop taking new orders', type: 'check', help: 'For repairs. Running plans go on. For days off, use Holidays below.' },
  { name: 'h2', label: 'Pausing a plan', type: 'heading' },
  { name: 'holdCutoff', label: 'Last time to pause lunch for the same day', type: 'time', required: true, half: true }, { name: 'eveningHoldCutoff', label: 'Last time to pause dinner for the same day', type: 'time', required: true, half: true },
  { name: 'maxHoldDays', label: 'Most days per pause', help: 'The app does not offer longer pauses. You can pause for longer on the Running plans page.', type: 'number', whole: true, min: 1, max: 60, required: true, half: true },
  { name: 'h3', label: 'Plans', type: 'heading' }, { name: 'planValidity', label: 'Longest a plan can be valid (days)', type: 'number', whole: true, min: 1, max: 365, required: true, half: true, help: 'The limit used on the Plans page. Existing plans keep their own number of days.' },
];
const DEFAULTS: Values = { morningCutoff: '09:00', eveningCutoff: '17:00', holdCutoff: '08:00', eveningHoldCutoff: '16:00', maxHoldDays: 2, planValidity: 40, codEnabled: true, upiEnabled: true, maintenanceMode: false };
/** Values are read the same way however they were stored: "true", true, "09:00". */
const read = (key: string, v: unknown) => (typeof DEFAULTS[key] === 'boolean' ? v === true || v === 'true' : typeof v === 'string' ? v.replace(/^"|"$/g, '') : v);
export default function Settings() {
  const q = useQuery({ queryKey: ['settings'], staleTime: 0, queryFn: async () => {
    const rows = await get<{ key: string; value: unknown; updated_at: string; by: Person | null }[]>(db.from('system_settings').select('key, value, updated_at, by:profiles!updated_by(full_name)').in('key', Object.keys(DEFAULTS)));
    const last = [...rows].sort((a, b) => (b.updated_at ?? '').localeCompare(a.updated_at ?? ''))[0];
    return { values: { ...DEFAULTS, ...Object.fromEntries(rows.map((r) => [r.key, read(r.key, r.value)])) } as Values, saved: new Set(rows.map((r) => r.key)), last };
  } });
  return (
    <div className="stack" style={{ maxWidth: 780 }}>
      <PageHead title="Settings" sub={q.data?.last ? `Last changed ${dateTime(q.data.last.updated_at)}${q.data.last.by ? ` by ${q.data.last.by.full_name}` : ''}` : 'Rules for ordering and pausing.'} />
      <Card><Load q={q} rows={8}>{({ values, saved }) => (
        <Form key={JSON.stringify(values)} fields={FIELDS} initial={values} submit="Save settings" done="Settings saved. The app uses them at once."
          onSubmit={async (v) => {
            const changed = Object.keys(DEFAULTS).filter((k) => v[k] !== values[k] || !saved.has(k));
            if (!changed.length) return;
            const at = new Date().toISOString();
            await write(db.from('system_settings').upsert(changed.map((key) => ({ key, value: v[key], updated_by: currentAdminId(), updated_at: at }))), 'key');
            await audit('SETTINGS_UPDATE', 'system_settings', null, Object.fromEntries(changed.map((k) => [k, { from: values[k], to: v[k] }])));
          }} />
      )}</Load></Card>
      <Holidays />
    </div>
  );
}
