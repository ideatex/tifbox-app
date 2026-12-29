'use client';
import { useQuery } from '@tanstack/react-query';
import { Plus, Trash2 } from 'lucide-react';
import { useState } from 'react';
import { audit, db, get, write } from '@/lib/db';
import { money } from '@/lib/format';
import { MEAL_TYPES, mealTypeName } from '@/lib/status';
import { usePlans, useZones, type Named } from '@/features/shared';
import { Button, Card, Empty, Load, PageHead } from '@/ui/controls';
import { FormDialog } from '@/ui/form';
import { Table } from '@/ui/list';
import { useShell } from '@/ui/overlay';

interface Zone { id: string; name: string }
interface Area { id: string; area_name: string; pincode: string | null; zone_id: string; zone: Named | null }
interface Price { id: string; selling_price: number; meal_type: string; plan_id: string; zone_id: string; zone: Named | null; plan: Named | null }
type Edit = { zone: Zone | 'new' } | { area: Area | 'new' } | { price: Price | 'new' } | null;
export default function Areas() {
  const { ask, run } = useShell();
  const plans = usePlans(), zoneOptions = useZones();
  const [edit, setEdit] = useState<Edit>(null);
  const zones = useQuery({ queryKey: ['zones'], queryFn: () => get<(Zone & { areas: { count: number }[] })[]>(db.from('zones').select('id, name, areas:zone_areas(count)').order('name')) });
  const areas = useQuery({ queryKey: ['areas'], queryFn: () => get<Area[]>(db.from('zone_areas').select('id, area_name, pincode, zone_id, zone:zones(name)').order('area_name').limit(1000)) });
  const prices = useQuery({ queryKey: ['area-prices'], queryFn: () => get<Price[]>(db.from('plan_prices').select('id, selling_price, meal_type, plan_id, zone_id, zone:zones(name), plan:plans(name)').limit(1000)) });
  const remove = async (table: 'zones' | 'zone_areas' | 'plan_prices', id: string, name: string, body: string) => { if ((await ask({ title: `Remove ${name}?`, body, action: 'Remove', danger: true })) !== null) await run(async () => { await write(db.from(table).delete().eq('id', id)); await audit('AREA_REMOVED', table, id, { name }); }, 'Removed.'); };
  const save = async (table: string, id: string | null, row: Record<string, unknown>) => { const [r] = await write<{ id: string }>(id ? db.from(table).update(row).eq('id', id) : db.from(table).insert(row)); await audit('AREA_SAVED', table, r.id, row); };
  const close = () => setEdit(null);
  return (
    <>
      <PageHead title="Areas and prices" sub="Group areas into zones. A zone can have its own plan prices." />
      <div className="stack">
        <div className="half-cols">
          <Card title="Zones" flush action={<Button small icon={Plus} onClick={() => setEdit({ zone: 'new' })}>Add zone</Button>}><Load q={zones}>{(rows) => rows.length ? <Table rows={rows} rowKey={(z) => z.id} onOpen={(z) => setEdit({ zone: z })} columns={[{ key: 'n', label: 'Zone', cell: (z) => z.name }, { key: 'c', label: 'Areas', right: true, cell: (z) => z.areas[0]?.count ?? 0 }]} actions={(z) => <Button small icon={Trash2} aria-label={`Remove ${z.name}`} onClick={() => void remove('zones', z.id, z.name, 'Its areas and prices may be removed too. Kitchens and orders that use the zone will stop it from being removed.')} />} /> : <Empty title="No zones yet" />}</Load></Card>
          <Card title="Areas" flush action={<Button small icon={Plus} onClick={() => setEdit({ area: 'new' })} disabled={!zoneOptions.length}>Add area</Button>}><Load q={areas}>{(rows) => rows.length ? <Table rows={rows} rowKey={(a) => a.id} onOpen={(a) => setEdit({ area: a })} columns={[{ key: 'n', label: 'Area', cell: (a) => a.area_name }, { key: 'p', label: 'Pincode', cell: (a) => a.pincode ?? '–' }, { key: 'z', label: 'Zone', cell: (a) => a.zone?.name ?? '–' }]} actions={(a) => <Button small icon={Trash2} aria-label={`Remove ${a.area_name}`} onClick={() => void remove('zone_areas', a.id, a.area_name, 'Riders who have this area keep the name until you change them.')} />} /> : <Empty title="No areas yet" />}</Load></Card>
        </div>
        <Card title="Zone prices" flush action={<Button small icon={Plus} onClick={() => setEdit({ price: 'new' })} disabled={!zoneOptions.length}>Add price</Button>}><Load q={prices}>{(rows) => rows.length ? <Table rows={rows} rowKey={(p) => p.id} onOpen={(p) => setEdit({ price: p })} columns={[{ key: 'p', label: 'Plan', cell: (p) => p.plan?.name ?? '–' }, { key: 'z', label: 'Zone', cell: (p) => p.zone?.name ?? '–' }, { key: 'm', label: 'Meal type', cell: (p) => mealTypeName(p.meal_type) }, { key: 'a', label: 'Price', right: true, cell: (p) => money(p.selling_price) }]} actions={(p) => <Button small icon={Trash2} aria-label="Remove price" onClick={() => void remove('plan_prices', p.id, 'this price', 'New orders go back to the normal plan price.')} />} /> : <Empty title="No zone prices">Every zone uses the normal plan prices. A kitchen&apos;s own price always comes first.</Empty>}</Load></Card>
      </div>
      {edit && 'zone' in edit && <FormDialog title={edit.zone === 'new' ? 'Add zone' : 'Rename zone'} onClose={close} submit="Save" done="Zone saved." initial={edit.zone === 'new' ? {} : { name: edit.zone.name }} fields={[{ name: 'name', label: 'Zone name', required: true, maxLength: 60 }]} onSubmit={(v) => save('zones', edit.zone === 'new' ? null : edit.zone.id, v)} />}
      {edit && 'area' in edit && <FormDialog title={edit.area === 'new' ? 'Add area' : 'Edit area'} onClose={close} submit="Save" done="Area saved." initial={edit.area === 'new' ? {} : { ...edit.area }} fields={[{ name: 'area_name', label: 'Area name', required: true, maxLength: 80 }, { name: 'zone_id', label: 'Zone', type: 'select', required: true, options: zoneOptions, half: true }, { name: 'pincode', label: 'Pincode', half: true, check: (v) => (/^[1-9]\d{5}$/.test(String(v)) ? null : 'Enter a 6-digit pincode.') }]} onSubmit={(v) => save('zone_areas', edit.area === 'new' ? null : edit.area.id, v)} />}
      {edit && 'price' in edit && <FormDialog title={edit.price === 'new' ? 'Add zone price' : 'Edit zone price'} onClose={close} submit="Save" done="Price saved. New orders use it at once." initial={edit.price === 'new' ? {} : { ...edit.price }} fields={[{ name: 'plan_id', label: 'Plan', type: 'select', required: true, options: plans }, { name: 'zone_id', label: 'Zone', type: 'select', required: true, options: zoneOptions, half: true }, { name: 'meal_type', label: 'Meal type', type: 'select', required: true, options: MEAL_TYPES, half: true }, { name: 'selling_price', label: 'Price', type: 'money', required: true, min: 1 }]} onSubmit={(v) => save('plan_prices', edit.price === 'new' ? null : edit.price.id, v)} />}
    </>
  );
}
