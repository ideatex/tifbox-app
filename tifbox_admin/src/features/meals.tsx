'use client';
import { useQuery } from '@tanstack/react-query';
import { Plus } from 'lucide-react';
import { useState } from 'react';
import { AppError, audit, db, get, write } from '@/lib/db';
import { money } from '@/lib/format';
import { MEAL_TYPES, mealType, mealTypeName } from '@/lib/status';
import { Badge, Button, Card, Empty, Load } from '@/ui/controls';
import { FormDialog, type Field, type Option } from '@/ui/form';
import { Table, Two, type Column } from '@/ui/list';
import { useShell } from '@/ui/overlay';

/** One meal of one kitchen (vendor_meals): the record customers see and order. Everything about meals in the panel uses this file. */
export interface Meal { id: string; vendor_id: string; title: string; meal_type: string | null; description: string | null; includes: string | null; price: number | null; offer_price: number | null; is_veg: boolean | null; calories: number | null; image_url: string | null; active: boolean | null; vendor?: { name: string } | null }
export const MEAL_COLUMNS = 'id, vendor_id, title, meal_type, description, includes, price, offer_price, is_veg, calories, image_url, active';
const label = (t: string | null) => mealTypeName(t);
export const price = (m: Meal) => m.offer_price ?? m.price;

export const COLUMNS: Column<Meal>[] = [
  { key: 't', label: 'Meal', cell: (m) => <Two a={m.title} b={m.description} />, csv: (m) => m.title, sort: 'title' },
  { key: 'k', label: 'Type', cell: (m) => label(m.meal_type), csv: (m) => label(m.meal_type), sort: 'meal_type' },
  { key: 'v', label: 'Food', cell: (m) => (m.is_veg === false ? 'Non-veg' : 'Veg'), csv: (m) => (m.is_veg === false ? 'Non-veg' : 'Veg') },
  { key: 'p', label: 'Price', right: true, cell: (m) => (m.offer_price ? <Two a={money(m.offer_price)} b={`was ${money(m.price)}`} /> : money(m.price)), csv: (m) => price(m), sort: 'price' },
  { key: 'a', label: 'Status', cell: (m) => (m.active ? <Badge tone="good">On sale</Badge> : <Badge>Off</Badge>), csv: (m) => (m.active ? 'On sale' : 'Off') },
];

/** Customers order a type, not a meal, so a kitchen can have only one of each on sale. The database checks this too, once it is updated. */
async function mustBeOnly(vendor: string, type: string | null, id?: string) {
  const others = await get<{ id: string; title: string; meal_type: string | null }[]>(db.from('vendor_meals').select('id, title, meal_type').eq('vendor_id', vendor).eq('active', true));
  const same = others.find((o) => o.id !== id && mealType(o.meal_type) === mealType(type));
  if (same) throw new AppError(`This kitchen already offers “${same.title}” as its ${label(type)} meal. Edit that one, or switch it off first.`);
}
const now = () => new Date().toISOString();

export function MealDialog({ meal, kitchen, kitchens, onClose }: { meal: Meal | null; kitchen?: string; kitchens?: Option[]; onClose: () => void }) {
  const fields: Field[] = [
    ...(kitchens && !meal ? [{ name: 'vendor_id', label: 'Kitchen', type: 'select', required: true, options: kitchens } as Field] : []),
    { name: 'title', label: 'Name', required: true, maxLength: 80, half: true }, { name: 'meal_type', label: 'Type', type: 'select', required: true, options: MEAL_TYPES, half: true },
    { name: 'description', label: 'Description', type: 'area', maxLength: 300, help: 'The app shows this with the meal.' }, { name: 'includes', label: 'What is included', maxLength: 200, help: 'For example: 4 roti, dal, sabzi, rice. The app shows it when there is no description.' },
    { name: 'price', label: 'Price', type: 'money', required: true, min: 1, half: true, help: 'Shown on the kitchen page for one meal. Customers pay the plan price.' }, { name: 'offer_price', label: 'Offer price', type: 'money', min: 1, half: true, check: (v, all) => (Number(v) >= Number(all.price) ? 'This must be lower than the price.' : null) },
    { name: 'calories', label: 'Calories', type: 'number', whole: true, min: 50, max: 3000 }, { name: 'image_url', label: 'Picture', type: 'image', folder: 'meals' }, { name: 'is_veg', label: 'Vegetarian', type: 'check', half: true }, { name: 'active', label: 'On sale', type: 'check', half: true },
  ];
  return (
    <FormDialog title={meal ? 'Edit meal' : 'Add meal'} onClose={onClose} submit="Save" done="Meal saved. The app shows it at once." fields={fields}
      initial={meal ? { ...meal, meal_type: mealType(meal.meal_type), is_veg: meal.is_veg !== false } : { is_veg: true, active: true }}
      onSubmit={async (v) => {
        const vendor = meal?.vendor_id ?? kitchen ?? (v.vendor_id as string);
        const same = meal?.active && mealType(meal.meal_type) === v.meal_type;
        if (v.active && !same) await mustBeOnly(vendor, v.meal_type, meal?.id);
        const [saved] = await write<{ id: string }>(meal ? db.from('vendor_meals').update({ ...v, updated_at: now() }).eq('id', meal.id) : db.from('vendor_meals').insert({ ...v, vendor_id: vendor }));
        await audit('MEAL_SAVED', 'vendor', vendor, { meal: v.title, meal_id: saved.id, type: v.meal_type, price: v.price, on_sale: v.active });
      }} />
  );
}

export function MealActions({ meal: m, onEdit }: { meal: Meal; onEdit: (m: Meal) => void }) {
  const { ask, run } = useShell();
  const turn = async (on: boolean) => {
    if (!on && (await ask({ title: `Switch off ${m.title}?`, body: 'New customers cannot order it. Plans that are already running go on, so the kitchen keeps cooking for them.', action: 'Switch off', danger: true })) === null) return;
    await run(async () => {
      if (on) await mustBeOnly(m.vendor_id, m.meal_type, m.id);
      await write(db.from('vendor_meals').update({ active: on, updated_at: now() }).eq('id', m.id));
      await audit(on ? 'MEAL_ON_SALE' : 'MEAL_OFF_SALE', 'vendor', m.vendor_id, { meal: m.title, meal_id: m.id });
    }, on ? 'Customers can order this meal.' : 'New customers can no longer order this meal.');
  };
  return <><Button small aria-label={`Edit ${m.title}`} onClick={() => onEdit(m)}>Edit</Button><Button small aria-label={`${m.active ? 'Switch off' : 'Put on sale'} ${m.title}`} onClick={() => void turn(!m.active)}>{m.active ? 'Switch off' : 'Put on sale'}</Button></>;
}

/** The same meals, on the page of one kitchen. */
export function KitchenMeals({ id }: { id: string }) {
  const [edit, setEdit] = useState<Meal | 'new' | null>(null);
  const q = useQuery({ queryKey: ['meals', id], queryFn: () => get<Meal[]>(db.from('vendor_meals').select(MEAL_COLUMNS).eq('vendor_id', id).order('created_at').order('id')) });
  return (
    <Card title="Meals" flush action={<Button small icon={Plus} onClick={() => setEdit('new')}>Add meal</Button>}>
      <Load q={q}>{(rows) => rows.length ? <Table rows={rows} rowKey={(m) => m.id} columns={COLUMNS} actions={(m) => <MealActions meal={m} onEdit={setEdit} />} /> : <Empty title="No meals yet">Until you add one, the app offers this kitchen with the standard Student, Office and Healthy meals.</Empty>}</Load>
      {edit && <MealDialog meal={edit === 'new' ? null : edit} kitchen={id} onClose={() => setEdit(null)} />}
    </Card>
  );
}

interface Kind { meal_type: string; description: string | null; image_url: string | null }
/** The text and picture of each type, for kitchens whose own meal has none. */
export function MealTypes() {
  const [edit, setEdit] = useState<Kind | null>(null);
  const q = useQuery({ queryKey: ['meal-types'], queryFn: () => get<Kind[]>(db.from('meal_category_settings').select('meal_type, description, image_url')) });
  return (
    <Card title="Meal types" flush>
      <p className="muted" style={{ padding: '0 20px 12px' }}>Customers choose one of these before a plan. The kitchen&apos;s own meal of that type is shown first. This text and picture are used when the kitchen has none.</p>
      <Load q={q} rows={3}>{(rows) => <Table rows={MEAL_TYPES.map((m) => rows.find((r) => r.meal_type.toUpperCase() === m.value) ?? { meal_type: m.value, description: null, image_url: null })} rowKey={(m) => m.meal_type} onOpen={setEdit} columns={[
        // eslint-disable-next-line @next/next/no-img-element
        { key: 'n', label: 'Meal type', cell: (m) => label(m.meal_type) }, { key: 'd', label: 'Description', cell: (m) => m.description ?? 'None' }, { key: 'i', label: 'Picture', cell: (m) => (m.image_url ? <img className="thumb" src={m.image_url} alt="" loading="lazy" /> : 'None') },
      ]} />}</Load>
      {edit && <FormDialog title={`${label(edit.meal_type)} meals`} onClose={() => setEdit(null)} submit="Save" done="Meal type saved. The app shows it at once." initial={{ ...edit }}
        fields={[{ name: 'description', label: 'Description', type: 'area', maxLength: 200 }, { name: 'image_url', label: 'Picture', type: 'image', folder: 'categories' }]}
        onSubmit={async (v) => { await write(db.from('meal_category_settings').upsert({ ...v, meal_type: edit.meal_type, updated_at: now() }), 'meal_type'); await audit('MEAL_TYPE_UPDATED', 'meal_type', null, { type: edit.meal_type }); }} />}
    </Card>
  );
}
