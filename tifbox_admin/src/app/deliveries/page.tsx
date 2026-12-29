'use client';
import { useState } from 'react';
import { Truck } from 'lucide-react';
import { db, rpc } from '@/lib/db';
import { addDays, money, phone, ref, today, weekday } from '@/lib/format';
import { MEAL, OFFERED, SLOT_VALUES, mealGroup, mealTypeName, slotName } from '@/lib/status';
import { MapLink, MealStatus, PLACE_COLUMNS, cashDue, mealValues, ownerFilter, placeText, useKitchens, useRiders, type Bill, type Named, type Person, type Place } from '@/features/shared';
import { MealDialog, canChange, type MealRef } from '@/features/meal-status';
import { Button, Note, PageHead, Tabs } from '@/ui/controls';
import { FormDialog } from '@/ui/form';
import { List, Two, useParams2, type Column } from '@/ui/list';

interface Row extends MealRef { pending_amount: number | null; person: Person | null; kitchen: Named | null; rider: Person | null; address: Place | null; order: (Bill & { meal_type: string | null }) | null }
const COLUMNS: Column<Row>[] = [
  { key: 'who', label: 'Customer', cell: (m) => <Two a={m.person?.full_name ?? 'Removed account'} b={phone(m.person?.phone)} />, csv: (m) => m.person?.full_name },
  { key: 'phone', label: 'Phone', cell: () => null, csv: (m) => m.person?.phone, minor: true },
  { key: 'meal', label: 'Meal', cell: (m) => <Two a={slotName(m.slot)} b={mealTypeName(m.order?.meal_type)} />, csv: (m) => `${slotName(m.slot)} ${mealTypeName(m.order?.meal_type)}`, sort: 'slot' },
  { key: 'address', label: 'Address', cell: (m) => <Two a={placeText(m.address) || '–'} b={<MapLink a={m.address} />} />, csv: (m) => placeText(m.address) },
  { key: 'kitchen', label: 'Kitchen', cell: (m) => m.kitchen?.name ?? 'None yet', csv: (m) => m.kitchen?.name },
  { key: 'rider', label: 'Rider', cell: (m) => m.rider?.full_name ?? 'None yet', csv: (m) => m.rider?.full_name },
  { key: 'cash', label: 'Cash due', right: true, cell: (m) => (cashDue(m) ? money(cashDue(m)) : '–'), csv: cashDue },
  { key: 'status', label: 'Status', cell: (m) => <MealStatus value={m.status} />, csv: (m) => mealGroup(m.status).label },
];

export default function Deliveries() {
  const kitchens = useKitchens(), riders = useRiders();
  const { get, set } = useParams2();
  const [meal, setMeal] = useState<Row | null>(null);
  const [cover, setCover] = useState(false);
  const now = today(), day = get('date') || now;
  return (
    <>
      <PageHead title="Deliveries" sub={day === 'all' ? 'All days' : weekday(day)}>{day !== 'all' && day >= now && <Button icon={Truck} onClick={() => setCover(true)}>Hand over a rider&apos;s meals</Button>}</PageHead>
      <Tabs label="Day" value={day} onChange={(d) => set({ date: d === now ? null : d, page: null })} items={[{ key: addDays(now, -1), label: 'Yesterday' }, { key: now, label: 'Today' }, { key: addDays(now, 1), label: 'Tomorrow' }]} />
      <List<Row> name="deliveries" columns={COLUMNS.filter((c) => c.key !== 'phone')} sort="slot" up search="Customer or phone" file="deliveries" size={50} rowKey={(m) => m.id} href={(m) => (m.order_id ? `/orders/view/?id=${m.order_id}` : `/customers/view/?id=${m.person?.id}`)}
        empty="No meals on this day" emptyHelp="Choose another date to see its deliveries."
        filters={[
          { key: 'date', label: 'Date', type: 'date', initial: now },
          { key: 'slot', label: 'Meal', options: (get('slot') === 'Breakfast' ? Object.keys(SLOT_VALUES) : OFFERED).map((s) => ({ value: s, label: s })) },
          { key: 'status', label: 'Status', options: MEAL.map((g) => ({ value: g.key, label: g.label })) },
          { key: 'kitchen', label: 'Kitchen', options: [{ value: 'none', label: 'None yet' }, ...kitchens] },
          { key: 'rider', label: 'Rider', options: [{ value: 'none', label: 'None yet' }, ...riders] },
        ]}
        load={async ({ search, filters: f, sort, up, from, to }) => {
          let q = db.from('meals_ledger').select(`id, order_id, status, delivery_date, slot, pending_amount, vendor_id, delivery_partner_id, person:profiles!user_id(id, full_name, phone), kitchen:vendors!vendor_id(name), rider:profiles!delivery_partner_id(full_name), address:addresses!address_id(${PLACE_COLUMNS}), order:orders!order_id(meal_type, amount, payment_status, payment_method)`, { count: 'exact' });
          if (search) { const s = await ownerFilter(search, 'user_id', 'order_id'); if (!s) return null; q = q.or(s); }
          if (f.date) q = q.eq('delivery_date', f.date);
          if (f.slot) q = q.in('slot', SLOT_VALUES[f.slot] ?? []);
          if (f.status) q = q.in('status', await mealValues(f.status));
          if (f.kitchen === 'none') q = q.is('vendor_id', null); else if (f.kitchen) q = q.eq('vendor_id', f.kitchen);
          if (f.rider === 'none') q = q.is('delivery_partner_id', null); else if (f.rider) q = q.eq('delivery_partner_id', f.rider);
          if ([f.rider, f.kitchen].includes('none')) { if (!f.status) q = q.not('status', 'in', `(${(await mealValues('done', 'ended', 'held')).join(',')})`); }
          return q.order('delivery_date', { ascending: false }).order(sort, { ascending: up }).order('id').range(from, to);
        }}
        actions={(m) => canChange(m, cashDue(m)) && <Button small aria-label={`Update ${m.person?.full_name ?? 'meal'} ${ref(m.order_id)}`} onClick={() => setMeal(m)}>Update</Button>} />
      {meal && <MealDialog meal={meal} due={cashDue(meal)} onClose={() => setMeal(null)} />}
      {cover && <FormDialog title={`Hand over meals, ${weekday(day)}`} onClose={() => setCover(false)} submit="Hand over" done="Meals handed over. The new rider sees them now."
        note={<Note>For a rider who is away. Only meals of this day that are not delivered yet move. Other days stay as they are.</Note>}
        fields={[{ name: 'from', label: 'From', type: 'select', options: riders, half: true, help: '“None” takes the meals that have no rider.' }, { name: 'to', label: 'To', type: 'select', required: true, options: riders, half: true }]}
        onSubmit={(v) => rpc('admin_cover_rider', { p_day: day, p_from: v.from, p_to: v.to })} />}
    </>
  );
}
