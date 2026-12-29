'use client';
import { useQuery } from '@tanstack/react-query';
import { Plus } from 'lucide-react';
import Link from 'next/link';
import { useState } from 'react';
import { COLUMNS, MEAL_COLUMNS, MealActions, MealDialog, MealTypes, type Meal } from '@/features/meals';
import { useKitchens } from '@/features/shared';
import { clean, db, get } from '@/lib/db';
import { MEAL_TYPES } from '@/lib/status';
import { Button, Note, PageHead, Tabs } from '@/ui/controls';
import { List, useParams2, type Column } from '@/ui/list';

const TABS = [{ key: 'all' as const, label: 'All meals' }, { key: 'types' as const, label: 'Meal types' }];
const KITCHEN: Column<Meal> = { key: 'kitchen', label: 'Kitchen', cell: (m) => <Link className="link" href={`/kitchens/view/?id=${m.vendor_id}&tab=meals`}>{m.vendor?.name ?? 'Kitchen'}</Link>, csv: (m) => m.vendor?.name };
const columns = [COLUMNS[0], KITCHEN, ...COLUMNS.slice(1)];

export default function Meals() {
  const { get: param, set } = useParams2();
  const tab = param('tab') === 'types' ? 'types' : 'all';
  const [edit, setEdit] = useState<Meal | 'new' | null>(null);
  const kitchens = useKitchens();
  return (
    <>
      <PageHead title="Meals" sub="What kitchens cook and customers order. Changes show in the app at once.">{tab === 'all' && <Button look="primary" icon={Plus} onClick={() => setEdit('new')}>Add meal</Button>}</PageHead>
      <Tabs label="Meals" items={TABS} value={tab} onChange={(t) => set({ tab: t === 'all' ? null : t, q: null, page: null, kitchen: null, type: null, status: null })} />
      {tab === 'types' ? <MealTypes /> : <>
        <Gaps />
        <List<Meal> name="meals" file="meals" search="Search meals" sort="title" up columns={columns} rowKey={(m) => m.id} empty="No meals yet" emptyHelp="Add the meals each kitchen cooks."
          filters={[{ key: 'kitchen', label: 'Kitchen', options: kitchens }, { key: 'type', label: 'Type', options: MEAL_TYPES }, { key: 'status', label: 'Status', options: [{ value: 'on', label: 'On sale' }, { value: 'off', label: 'Off' }] }]}
          load={(a) => {
            let q = db.from('vendor_meals').select(`${MEAL_COLUMNS}, vendor:vendors!vendor_id!inner(name)`, { count: 'exact' }).is('vendor.deleted_at', null).order(a.sort, { ascending: a.up }).order('id').range(a.from, a.to);
            const t = clean(a.search);
            if (t) q = q.or(`title.ilike.%${t}%,description.ilike.%${t}%,includes.ilike.%${t}%`);
            if (a.filters.kitchen) q = q.eq('vendor_id', a.filters.kitchen);
            if (a.filters.type) q = q.ilike('meal_type', `${a.filters.type}%`);
            if (a.filters.status) q = a.filters.status === 'on' ? q.eq('active', true) : q.not('active', 'is', true);
            return q;
          }}
          actions={(m) => <MealActions meal={m} onEdit={setEdit} />} />
      </>}
      {edit && <MealDialog meal={edit === 'new' ? null : edit} kitchens={kitchens} onClose={() => setEdit(null)} />}
    </>
  );
}

/** Open kitchens that have nothing on sale, and what the app does about it. */
function Gaps() {
  const { data } = useQuery({ queryKey: ['meals', 'gaps'], queryFn: () => get<{ id: string; name: string; meals: { active: boolean | null }[] }[]>(db.from('vendors').select('id, name, meals:vendor_meals(active)').eq('is_active', true).is('deleted_at', null).order('name').limit(1000)) });
  const off = (data ?? []).filter((v) => v.meals.length && !v.meals.some((m) => m.active)), none = (data ?? []).filter((v) => !v.meals.length);
  const names = (rows: { id: string; name: string }[]) => rows.map((v, i) => <span key={v.id}>{i > 0 && ', '}<Link className="link" href={`/kitchens/view/?id=${v.id}&tab=meals`}>{v.name}</Link></span>);
  if (!off.length && !none.length) return null;
  return <Note tone="warn">{off.length > 0 && <>All meals are off, so customers cannot order from: {names(off)}. </>}{none.length > 0 && <>No meals added yet, so the app offers the standard types from: {names(none)}.</>}</Note>;
}
