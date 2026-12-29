'use client';
import { useQuery } from '@tanstack/react-query';
import { Plus } from 'lucide-react';
import { useState } from 'react';
import { audit, db, get, write } from '@/lib/db';
import { money, plural, titled } from '@/lib/format';
import { MEAL_TYPES, mealTypeName } from '@/lib/status';
import { Badge, Button, Card, Empty, Load, Note, PageHead } from '@/ui/controls';
import { FormDialog, type Field } from '@/ui/form';
import { Table, Two } from '@/ui/list';

interface Plan { id: string; name: string; type: string; price: number; meals_count: number; validity_days: number | null; description: string | null; image_url: string | null; is_active: boolean | null; meal_type: string | null; meal_prices: Record<string, number> | null }
/** Read from the plan the way the app's own database function does it. */
const perDay = (p: Plan) => (p.type === 'trial' ? 1 : /\b(two|twice|double)/i.test(p.name) ? 2 : /\b(one|once|single)/i.test(p.name) ? 1 : p.meals_count >= (p.type === 'weekly' ? 14 : 45) ? 2 : 1);
/** The app shows one plan of each kind, so a second one on sale is never seen. */
function overlaps(plans: Plan[]) {
  const sale = plans.filter((p) => p.is_active !== false);
  return sale.flatMap((a, i) => sale.slice(i + 1).filter((b) => a.type === b.type && perDay(a) === perDay(b) && (!a.meal_type || !b.meal_type || a.meal_type === b.meal_type)).map((b) => `“${a.name}” and “${b.name}”`));
}
export default function Plans() {
  const [edit, setEdit] = useState<Plan | 'new' | null>(null);
  const q = useQuery({ queryKey: ['plans'], queryFn: () => get<Plan[]>(db.from('plans').select('id, name, type, price, meals_count, validity_days, description, image_url, is_active, meal_type, meal_prices').order('is_active', { ascending: false }).order('price')) });
  const longest = useQuery({ queryKey: ['setting', 'planValidity'], queryFn: async () => Number((await get<{ value: unknown } | null>(db.from('system_settings').select('value').eq('key', 'planValidity').maybeSingle()))?.value ?? 40) }).data ?? 40;
  const fields: Field[] = [
    { name: 'name', label: 'Name', required: true, maxLength: 60, help: 'Write “One-Time” or “Two-Times” in the name. The app reads the meals per day from it.' },
    { name: 'type', label: 'Type', type: 'select', required: true, half: true, options: ['trial', 'weekly', 'monthly'].map((v) => ({ value: v, label: titled(v) })) },
    { name: 'meals_count', label: 'Meals', type: 'number', whole: true, required: true, min: 1, max: 200, half: true, check: (v, all) => (all.type === 'trial' && Number(v) !== 1 ? 'A trial is always 1 meal.' : null) },
    { name: 'price', label: 'Normal price', type: 'money', required: true, min: 1, half: true }, { name: 'validity_days', label: 'Valid for (days)', type: 'number', whole: true, required: true, min: 1, max: longest, half: true, help: `At most ${longest} days (from Settings).` },
    { name: 'meal_type', label: 'Only for', type: 'select', options: MEAL_TYPES, help: 'Leave empty to sell it with every meal type.' },
    ...MEAL_TYPES.map((m): Field => ({ name: `mp_${m.value}`, label: `${m.label} price`, type: 'money', min: 1, half: true })),
    { name: 'description', label: 'Description', type: 'area', maxLength: 300 }, { name: 'image_url', label: 'Picture', type: 'image', folder: 'plans' }, { name: 'is_active', label: 'On sale', type: 'check', help: 'Turning this off does not affect customers who already have the plan.' },
  ];
  return (
    <>
      <PageHead title="Plans" sub="What customers can buy in the app."><Button look="primary" icon={Plus} onClick={() => setEdit('new')}>Add plan</Button></PageHead>
      {q.data && overlaps(q.data).length > 0 && <Note tone="warn">The app shows one plan for each type and number of meals a day. These overlap, so customers see only one of them: {overlaps(q.data).join('; ')}.</Note>}
      <Card flush><Load q={q}>{(rows) => rows.length ? <Table rows={rows} rowKey={(p) => p.id} onOpen={setEdit} columns={[
        { key: 'n', label: 'Plan', cell: (p) => <Two a={p.name} b={p.description} /> }, { key: 't', label: 'Type', cell: (p) => <Two a={titled(p.type)} b={`${perDay(p)} a day${p.meal_type ? `, ${mealTypeName(p.meal_type)} only` : ''}`} /> }, { key: 'm', label: 'Meals', right: true, cell: (p) => p.meals_count }, { key: 'v', label: 'Valid for', right: true, cell: (p) => (p.validity_days ? plural(p.validity_days, 'day') : '–') },
        ...MEAL_TYPES.map((m) => ({ key: m.value, label: m.label, right: true, cell: (p: Plan) => money(p.meal_prices?.[m.value] ?? p.price) })), { key: 's', label: 'Status', cell: (p) => (p.is_active === false ? <Badge>Off</Badge> : <Badge tone="good">On sale</Badge>) },
      ]} /> : <Empty title="No plans yet" />}</Load></Card>
      {edit && <FormDialog wide title={edit === 'new' ? 'Add plan' : 'Edit plan'} onClose={() => setEdit(null)} submit="Save" done="Plan saved. The app shows it at once." fields={fields}
        note={<Note>A kitchen price or an area price is used before these prices. Customers who already ordered keep what they paid.</Note>}
        initial={edit === 'new' ? { type: 'weekly', is_active: true, validity_days: 7 } : { ...edit, is_active: edit.is_active !== false, ...Object.fromEntries(MEAL_TYPES.map((m) => [`mp_${m.value}`, edit.meal_prices?.[m.value] ?? null])) }}
        onSubmit={async (v) => {
          const { mp_STUDENT, mp_OFFICE, mp_HEALTHY, ...rest } = v;
          const own = Object.fromEntries(Object.entries({ STUDENT: mp_STUDENT, OFFICE: mp_OFFICE, HEALTHY: mp_HEALTHY }).filter(([, x]) => x));
          const row = { ...rest, meal_prices: Object.keys(own).length ? own : null, updated_at: new Date().toISOString() };
          const [saved] = await write<{ id: string }>(edit === 'new' ? db.from('plans').insert(row) : db.from('plans').update(row).eq('id', edit.id));
          await audit(edit === 'new' ? 'PLAN_CREATED' : 'PLAN_UPDATED', 'plan', saved.id, { name: v.name, price: v.price, on_sale: v.is_active });
        }} />}
    </>
  );
}
