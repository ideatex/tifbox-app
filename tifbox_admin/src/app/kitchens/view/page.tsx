'use client';
import { useQuery } from '@tanstack/react-query';
import { Check, KeyRound, Pencil, Plus, Power, Trash2 } from 'lucide-react';
import Link from 'next/link';
import { useState } from 'react';
import { audit, db, get, rpc, write } from '@/lib/db';
import { clock, date, money, phone } from '@/lib/format';
import { MEAL_TYPES, OFFERED, mealTypeName, offered } from '@/lib/status';
import { ABOUT, NEW_PLACE, PLACE, PRIVATE } from '@/features/kitchen-form';
import { KitchenHolds } from '@/features/holds';
import { ResetPassword } from '@/features/people';
import { KitchenMeals } from '@/features/meals';
import { PayoutDialog } from '@/features/payout';
import { KitchenUpi } from '@/features/upi';
import { isId, useId2 } from '@/features/shared';
import { balance } from '@/features/balance';
import { Badge, Button, Card, Empty, Facts, Load, Note, PageHead, Tabs } from '@/ui/controls';
import { FormDialog, type Field, type Values } from '@/ui/form';
import { Table, Two, useParams2 } from '@/ui/list';
import { useShell } from '@/ui/overlay';

interface Kitchen { id: string; profile_id: string | null; name: string; contact_name: string; phone: string | null; whatsapp: string | null; is_active: boolean; is_approved: boolean | null; is_veg: boolean; is_verified: boolean; cuisine: string | null; area: string | null; description: string | null; eta: string | null; starting_price: number | null; active_slots: string[] | null; banner_url: string | null; rating: number | null; rating_count?: number | null; created_at: string }
interface Secret { id: string; email: string; gst_no: string | null; negotiated_price: number | null; payout_details: Record<string, string> | null }
type Tab = 'about' | 'outlets' | 'meals' | 'photos' | 'holds' | 'payouts';
const TABS: { key: Tab; label: string }[] = [{ key: 'about', label: 'About' }, { key: 'outlets', label: 'Outlets and hours' }, { key: 'meals', label: 'Meals and prices' }, { key: 'photos', label: 'Photos' }, { key: 'holds', label: 'Meal holds' }, { key: 'payouts', label: 'Payouts' }];
const KEYS = 'id, profile_id, name, contact_name, phone, whatsapp, is_active, is_approved, is_veg, is_verified, cuisine, area, description, eta, starting_price, active_slots, banner_url, rating, created_at';
const PAY: Field[] = [{ name: 'account_name', label: 'Account name', maxLength: 80 }, { name: 'account_number', label: 'Account number', maxLength: 24, half: true, check: (v) => (/^\d{6,20}$/.test(String(v)) ? null : 'Enter digits only.') }, { name: 'ifsc', label: 'IFSC', maxLength: 11, half: true, check: (v) => (/^[A-Z]{4}0[A-Z0-9]{6}$/i.test(String(v)) ? null : 'Enter an 11-character IFSC.') }, { name: 'upi_id', label: 'UPI ID for payouts', maxLength: 80, help: 'Where you send the kitchen its money. Customers never see it.' }];
const now = () => new Date().toISOString();

/** Bank and contact details are kept apart from what customers can read. */
const secrets = async (id: string) => (await rpc<Secret[]>('admin_vendor_private')).find((r) => r.id === id) ?? null;
export default function KitchenPage() {
  const id = useId2(), ok = isId(id);
  const { get: param, set } = useParams2();
  const tab = (TABS.find((t) => t.key === param('tab'))?.key ?? 'about') as Tab;
  const { ask, run } = useShell();
  const [open, setOpen] = useState<'edit' | 'password' | 'bank' | null>(null);
  const q = useQuery({ queryKey: ['kitchen', id], enabled: ok, queryFn: async () => get<Kitchen | null>(db.from('vendors').select(`${KEYS}, rating_count`).eq('id', id).maybeSingle()) });
  const secret = useQuery({ queryKey: ['kitchen-private', id], enabled: ok, queryFn: () => secrets(id) });
  if (!ok) return <Empty title="No kitchen chosen"><Link href="/kitchens/">See all kitchens</Link></Empty>;
  return (
    <Load q={q} rows={8}>{(v) => {
      if (!v) return <Empty title="This kitchen does not exist"><Link href="/kitchens/">See all kitchens</Link></Empty>;
      const toggle = async () => {
        if (v.is_active && (await ask({ title: `Switch off ${v.name}?`, body: 'Customers can no longer see it or order from it. Running plans go on.', action: 'Switch off', danger: true })) === null) return;
        await run(async () => { await write(db.from('vendors').update({ is_active: !v.is_active, updated_at: now() }).eq('id', id)); await audit(v.is_active ? 'VENDOR_SWITCHED_OFF' : 'VENDOR_SWITCHED_ON', 'vendor', id); }, v.is_active ? 'Kitchen switched off.' : 'Kitchen is open for orders.');
      };
      const approve = () => run(async () => { await write(db.from('vendors').update({ is_approved: true, is_active: true, updated_at: now() }).eq('id', id)); await audit('VENDOR_APPROVED', 'vendor', id); }, 'Kitchen approved and open for orders.');
      const pay = secret.data?.payout_details ?? {};
      return (
        <>
          <PageHead back={{ href: '/kitchens/', label: 'Kitchens' }} title={v.name} sub={<>{v.is_approved === false ? <Badge tone="warn">{v.is_active ? 'Not approved, but on sale' : 'Waiting for approval'}</Badge> : v.is_active ? <Badge tone="good">Open</Badge> : <Badge>Switched off</Badge>}{v.rating_count ? <span>Rated {Number(v.rating).toFixed(1)} by {v.rating_count}</span> : <span>No ratings yet</span>}</>}>
            {v.is_approved === false && <Button look="primary" icon={Check} onClick={() => void approve()}>Approve</Button>}
            {(v.is_active || v.is_approved !== false) && <Button icon={Power} onClick={() => void toggle()}>{v.is_active ? 'Switch off' : 'Switch on'}</Button>}
            <Button icon={Pencil} onClick={() => setOpen('edit')} disabled={!secret.data}>Edit</Button>
          </PageHead>
          {v.is_approved === false && v.is_active && <Note tone="warn">Nobody has approved this kitchen, but it is switched on, so customers can already order from it. Approve it, or switch it off until you have checked it.</Note>}
          <Tabs label="Kitchen sections" items={TABS} value={tab} onChange={(t) => set({ tab: t === 'about' ? null : t })} />
          {tab === 'about' && <div className="half-cols">
            <Card title="Shown to customers"><Facts items={[['Area', v.area], ['Cuisine', v.cuisine], ['Food', v.is_veg ? 'Veg only' : 'Veg and non-veg'], ['Meals served', offered(v.active_slots).join(', ')], ['Delivery time', v.eta], ['Price from', v.starting_price ? money(v.starting_price) : null], ['Verified', v.is_verified ? 'Yes' : 'No'], ['About', v.description]]} /></Card>
            <div className="stack">
              <InApp id={id} on={v.is_active} served={v.active_slots} />
              <KitchenUpi id={id} name={v.name} />
              <Card title="Contact" action={v.profile_id && <Button small icon={KeyRound} onClick={() => setOpen('password')}>Set new password</Button>}><Load q={secret} rows={3}>{(s) => <Facts items={[['Person', v.contact_name], ['Phone', phone(v.phone)], ['WhatsApp', phone(v.whatsapp)], ['Sign-in email', s?.email], ['Added', date(v.created_at)]]} />}</Load></Card>
              <Card title="Business" action={<Button small onClick={() => setOpen('bank')} disabled={!secret.data}>Bank details</Button>}><Load q={secret} rows={3}>{(s) => <Facts items={[['GST number', s?.gst_no], ['Price per meal', s?.negotiated_price ? money(s.negotiated_price) : null], ['Account name', pay.account_name], ['Account', pay.account_number && `${'•'.repeat(4)} ${pay.account_number.slice(-4)}`], ['IFSC', pay.ifsc], ['UPI for payouts', pay.upi_id]]} />}</Load></Card>
            </div>
          </div>}
          {tab === 'outlets' && <Outlets id={id} />}
          {tab === 'meals' && <div className="stack"><KitchenMeals id={id} /><Prices id={id} /></div>}
          {tab === 'photos' && <Photos id={id} />}
          {tab === 'holds' && <KitchenHolds id={id} />}
          {tab === 'payouts' && <Payouts id={id} name={v.name} />}
          {open === 'edit' && <FormDialog wide title={`Edit ${v.name}`} onClose={() => setOpen(null)} submit="Save" done="Kitchen saved." fields={[...ABOUT, ...PRIVATE]} initial={{ ...v, active_slots: offered(v.active_slots), gst_no: secret.data?.gst_no, negotiated_price: secret.data?.negotiated_price }}
            onSubmit={async (x) => { await write(db.from('vendors').update({ ...x, kitchen_name: x.name, business_name: x.name, updated_at: now() }).eq('id', id)); await audit('VENDOR_UPDATED', 'vendor', id, { name: x.name }); }} />}
          {open === 'bank' && <FormDialog title="Bank details" onClose={() => setOpen(null)} submit="Save" done="Bank details saved." fields={PAY} initial={pay}
            onSubmit={async (x) => { await write(db.from('vendors').update({ payout_details: { ...pay, ...x, ifsc: x.ifsc?.toUpperCase() ?? null }, updated_at: now() }).eq('id', id)); await audit('VENDOR_BANK_UPDATED', 'vendor', id); }} />}
          {open === 'password' && v.profile_id && <ResetPassword id={v.profile_id} name={v.name} onClose={() => setOpen(null)} />}
        </>
      );
    }}</Load>
  );
}

/** Asks the same database functions as the app, from the kitchen's own door, so this is what a customer next to it gets. */
function InApp({ id, on, served }: { id: string; on: boolean; served: string[] | null }) {
  const q = useQuery({ queryKey: ['kitchen-in-app', id, on, served], queryFn: async () => {
    const [places, hours] = await Promise.all([
      get<{ geo_lat: number | null; geo_lng: number | null; is_default: boolean }[]>(db.from('vendor_locations').select('geo_lat, geo_lng, is_default').eq('vendor_id', id).eq('active', true).is('deleted_at', null).order('is_default', { ascending: false })),
      get<{ slot_name: string; active: boolean }[]>(db.from('vendor_slots').select('slot_name, active').eq('vendor_id', id)),
    ]);
    const slots = hours.length ? offered(hours.filter((h) => h.active).map((h) => h.slot_name)) : offered(served);
    const door = places.find((p) => p.geo_lat);
    const types = on && door ? await rpc<{ meal_type: string; plan_count: number; from_per_meal: number | null }[]>('customer_meal_categories', { p_vendor_id: id, p_lat: door.geo_lat, p_lng: door.geo_lng }) : [];
    const why = !on ? 'The kitchen is switched off.' : !places.length ? 'It has no open outlet.' : !door ? 'Its outlet has no location on the map.' : !slots.length ? 'Lunch and dinner are both switched off.' : null;
    const checked = on && !!door;
    return { slots, types, why, noMeals: checked && !types.length, plans: types.some((t) => t.plan_count > 0) };
  } });
  return <Card title="In the customer app now"><Load q={q} rows={3}>{(a) => <Facts items={[['Customers see it', a.why ? `No. ${a.why}` : 'Yes'], ['Delivery times', a.slots.join(', ') || 'None'], ...(a.noMeals ? [['Meals on sale', 'None, so nobody can order. Switch one on under “Meals and prices”.'] as [string, string]] : []), ...a.types.map((t): [string, string] => [mealTypeName(t.meal_type), t.plan_count ? `${t.plan_count} plans, from ${money(t.from_per_meal)} a meal` : 'No plan to buy'])]} />}</Load></Card>;
}

interface Outlet { id: string; name: string; address_line1: string; locality: string | null; city: string; pincode: string; geo_lat: number | null; geo_lng: number | null; serviceable_radius: number | null; active: boolean; is_default: boolean }
interface Slot { id: string; slot_name: string; start_time: string | null; end_time: string | null; active: boolean; order_cutoff?: string | null; days?: number[] | null }
const WEEK = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const weekdays = (d: number[] | null | undefined) => (!d?.length || d.length === 7 ? 'Every day' : WEEK.filter((_, i) => d.includes(i + 1)).join(', '));
function Outlets({ id }: { id: string }) {
  const [edit, setEdit] = useState<Outlet | 'new' | null>(null);
  const [slot, setSlot] = useState<Slot | 'new' | null>(null);
  const q = useQuery({ queryKey: ['outlets', id], queryFn: () => get<Outlet[]>(db.from('vendor_locations').select('id, name, address_line1, locality, city, pincode, geo_lat, geo_lng, serviceable_radius, active, is_default').eq('vendor_id', id).is('deleted_at', null).order('is_default', { ascending: false })) });
  const hours = useQuery({ queryKey: ['slots', id], queryFn: () => get<Slot[]>(db.from('vendor_slots').select('id, slot_name, start_time, end_time, active, order_cutoff, days').eq('vendor_id', id).order('start_time')) });
  return (
    <div className="stack">
      <Card title="Outlets" flush action={<Button small icon={Plus} onClick={() => setEdit('new')}>Add outlet</Button>}><Load q={q}>{(rows) => rows.length ? <Table rows={rows} rowKey={(o) => o.id} columns={[
        { key: 'n', label: 'Outlet', cell: (o) => <Two a={`${o.name}${o.is_default ? ' (main)' : ''}`} b={[o.address_line1, o.locality, o.city, o.pincode].filter(Boolean).join(', ')} /> },
        { key: 'r', label: 'Delivers up to', cell: (o) => (o.serviceable_radius ? `${(o.serviceable_radius / 1000).toFixed(1)} km` : '–') },
        { key: 'm', label: 'Map', cell: (o) => (o.geo_lat ? <a className="link" target="_blank" rel="noreferrer" href={`https://www.google.com/maps?q=${o.geo_lat},${o.geo_lng}`}>Open map</a> : <Badge tone="warn">No location</Badge>) },
        { key: 'a', label: 'Status', cell: (o) => (o.active ? <Badge tone="good">Open</Badge> : <Badge>Closed</Badge>) },
      ]} actions={(o) => <Button small onClick={() => setEdit(o)}>Edit</Button>} /> : <Empty title="No outlets">Customers cannot order until the kitchen has an outlet with a location.</Empty>}</Load></Card>
      <Card title="Delivery hours" flush action={<Button small icon={Plus} onClick={() => setSlot('new')}>Add hours</Button>}>{hours.data?.length === 0 && <p className="muted" style={{ padding: '0 20px 12px' }}>Until hours are added, the app uses “Meals served” from the About page. Once you add the first hours, only meals with hours can be ordered, so add every meal the kitchen cooks.</p>}<Load q={hours}>{(rows) => rows.length ? <Table rows={rows} rowKey={(s) => s.id} columns={[{ key: 'n', label: 'Meal', cell: (s) => s.slot_name }, { key: 't', label: 'Delivered between', cell: (s) => `${clock(s.start_time)} and ${clock(s.end_time)}` }, { key: 'o', label: 'Order until', cell: (s: Slot) => (s.order_cutoff ? clock(s.order_cutoff) : 'As in Settings') }, { key: 'd', label: 'Delivery days', cell: (s: Slot) => weekdays(s.days) }, { key: 'a', label: 'Status', cell: (s) => (!offered([s.slot_name]).length ? <Badge>No longer offered</Badge> : s.active ? <Badge tone="good">On</Badge> : <Badge>Off</Badge>) }]} actions={(s) => offered([s.slot_name]).length > 0 && <Button small onClick={() => setSlot(s)}>Edit</Button>} /> : <Empty title="No hours set" />}</Load></Card>
      {edit && <FormDialog wide title={edit === 'new' ? 'Add outlet' : 'Edit outlet'} onClose={() => setEdit(null)} submit="Save" done="Outlet saved." initial={edit === 'new' ? { ...NEW_PLACE, active: true, is_default: !q.data?.length } : { ...edit }}
        fields={[...PLACE, { name: 'active', label: 'Open for orders', type: 'check', half: true }, { name: 'is_default', label: 'Main outlet', type: 'check', half: true }]}
        onSubmit={async (v) => {
          const [row] = edit === 'new' ? await write<{ id: string }>(db.from('vendor_locations').insert({ ...v, vendor_id: id })) : await write<{ id: string }>(db.from('vendor_locations').update({ ...v, updated_at: now() }).eq('id', edit.id));
          if (v.is_default && (q.data?.length ?? 0) > 0) await get(db.from('vendor_locations').update({ is_default: false }).eq('vendor_id', id).neq('id', row.id));
          await audit('OUTLET_SAVED', 'vendor', id, { outlet: v.name });
        }} />}
      {slot && <FormDialog title={slot === 'new' ? 'Add hours' : 'Edit hours'} onClose={() => setSlot(null)} submit="Save" done="Hours saved." initial={slot === 'new' ? { slot_name: 'Lunch', active: true, days: WEEK } : { ...slot, start_time: slot.start_time?.slice(0, 5), end_time: slot.end_time?.slice(0, 5), order_cutoff: slot.order_cutoff?.slice(0, 5), days: slot.days?.length ? WEEK.filter((_, i) => slot.days!.includes(i + 1)) : WEEK }}
        fields={[{ name: 'slot_name', label: 'Meal', type: 'select', required: true, options: OFFERED.map((v) => ({ value: v, label: v })), check: (v) => (hours.data?.some((s) => s.slot_name === v && (slot === 'new' || s.id !== slot.id)) ? 'This meal already has hours.' : null) }, { name: 'start_time', label: 'From', type: 'time', required: true, half: true }, { name: 'end_time', label: 'Until', type: 'time', required: true, half: true, check: (v, all) => (String(v) <= String(all.start_time) ? 'This must be after the start.' : null) }, { name: 'order_cutoff', label: 'Last time to order for the same day', type: 'time' as const, help: 'Leave it empty to use the time from Settings.', check: (v: unknown, all: Values) => (String(v) > String(all.end_time) ? 'This must not be after the delivery hours.' : null) }, { name: 'days', label: 'Delivery days', type: 'many' as const, required: true, options: WEEK.map((d) => ({ value: d, label: d })), help: 'For new orders. Meals already planned stay on their day. Use a hold to move those.' }, { name: 'active', label: 'Offered now', type: 'check' }]}
        onSubmit={async (x) => { const v: Values = { ...x, days: x.days.length === 7 ? null : WEEK.flatMap((d, i) => (x.days.includes(d) ? [i + 1] : [])) }; await write(slot === 'new' ? db.from('vendor_slots').insert({ ...v, vendor_id: id }) : db.from('vendor_slots').update({ ...v, updated_at: now() }).eq('id', slot.id)); await audit('HOURS_SAVED', 'vendor', id, { meal: v.slot_name, order_until: v.order_cutoff, days: v.days }); }} />}
    </div>
  );
}

interface PriceRow { plan_id: string; meal_type: string; selling_price: number | null; vendor_price: number }
interface Plan { id: string; name: string; price: number; meal_prices: Record<string, number> | null }
function Prices({ id }: { id: string }) {
  const { say } = useShell();
  const [edits, setEdits] = useState<Record<string, string>>({});
  const [busy, setBusy] = useState(false);
  const q = useQuery({ queryKey: ['prices', id], queryFn: async () => {
    const [plans, prices, hidden] = await Promise.all([get<Plan[]>(db.from('plans').select('id, name, price, meal_prices').eq('is_active', true).order('price')), get<PriceRow[]>(db.from('vendor_prices').select('plan_id, meal_type, selling_price, vendor_price').eq('vendor_id', id)), get<{ plan_id: string; meal_type: string; is_active: boolean | null }[]>(db.from('vendor_plans').select('plan_id, meal_type, is_active').eq('vendor_id', id))]);
    return { plans, prices, hidden };
  } });
  const run = useShell().run;
  return <Load q={q}>{({ plans, prices, hidden }) => {
    const sold = (p: string, t: string) => hidden.find((x) => x.plan_id === p && x.meal_type === t)?.is_active !== false;
    const offer = (p: Plan, t: string, on: boolean) => run(async () => {
      const price = Number(find(p.id, t)?.selling_price ?? p.meal_prices?.[t] ?? p.price);
      await write(db.from('vendor_plans').upsert({ vendor_id: id, plan_id: p.id, meal_type: t, price, is_active: on, updated_at: now() }, { onConflict: 'vendor_id,plan_id,meal_type' }));
      await audit(on ? 'VENDOR_PLAN_OFFERED' : 'VENDOR_PLAN_HIDDEN', 'vendor', id, { plan: p.name, meal_type: t });
    }, on ? 'Customers can buy this plan from the kitchen.' : 'This kitchen no longer offers the plan.');
    const find = (p: string, t: string) => prices.find((x) => x.plan_id === p && x.meal_type === t);
    const stored = (p: string, t: string, k: 'selling_price' | 'vendor_price') => { const x = find(p, t)?.[k]; return x ? String(Number(x)) : ''; };
    const value = (p: string, t: string, k: 'selling_price' | 'vendor_price') => edits[`${p}|${t}|${k}`] ?? stored(p, t, k);
    const save = async () => {
      const rows: Record<string, unknown>[] = [], gone: PriceRow[] = [];
      for (const p of plans) for (const { value: t, label } of MEAL_TYPES) {
        if (edits[`${p.id}|${t}|selling_price`] === undefined && edits[`${p.id}|${t}|vendor_price`] === undefined) continue;
        const sell = value(p.id, t, 'selling_price').trim(), cost = value(p.id, t, 'vendor_price').trim();
        const old = find(p.id, t);
        if (!sell && !cost) { if (old) gone.push(old); continue; }
        if (!(Number(sell) > 0) || !(Number(cost) >= 0)) return say(`${p.name}, ${label}: enter a price above 0.`, true);
        if (cost && Number(cost) > Number(sell)) return say(`${p.name}, ${label}: the kitchen gets more than the customer pays.`, true);
        rows.push({ vendor_id: id, plan_id: p.id, meal_type: t, selling_price: Number(sell), vendor_price: cost ? Number(cost) : Number(sell), updated_at: now() });
      }
      if (!rows.length && !gone.length) return say('There is nothing to save.');
      setBusy(true);
      const ok = await run(async () => {
        if (rows.length) await write(db.from('vendor_prices').upsert(rows, { onConflict: 'vendor_id,plan_id,meal_type' }));
        for (const g of gone) await write(db.from('vendor_prices').delete().eq('vendor_id', id).eq('plan_id', g.plan_id).eq('meal_type', g.meal_type));
        await audit('VENDOR_PRICES_SAVED', 'vendor', id, { changed: rows.length, removed: gone.length });
      }, 'Prices saved. New orders use them at once.');
      setBusy(false);
      if (ok) setEdits({});
    };
    return (
      <Card title="Plan prices" flush action={<Button look="primary" small busy={busy} disabled={!Object.keys(edits).length} onClick={() => void save()}>Save prices</Button>}>
        <p className="muted" style={{ padding: '0 20px 12px' }}>Leave a price empty to use the area price or the plan&apos;s normal price, shown in grey. If you leave the kitchen&apos;s share empty, it is saved as the full price. Untick “Offered” to hide a plan for this kitchen only: that is saved at once.</p>
        <div className="table-wrap"><table className="table price-grid">
          <thead><tr><th scope="col">Plan</th>{MEAL_TYPES.map((t) => <th key={t.value} scope="col">{t.label}<br />customer pays / kitchen gets</th>)}</tr></thead>
          <tbody>{plans.map((p) => <tr key={p.id}><th scope="row" style={{ color: 'inherit' }}>{p.name}</th>{MEAL_TYPES.map(({ value: t, label }) => <td key={t}><div style={{ display: 'flex', gap: 6 }}>{(['selling_price', 'vendor_price'] as const).map((k) => <input key={k} inputMode="decimal" aria-label={`${p.name}, ${label}, ${k === 'selling_price' ? 'customer pays' : 'kitchen gets'}`} placeholder={k === 'selling_price' ? String(p.meal_prices?.[t] ?? p.price) : '–'} value={value(p.id, t, k)} onChange={(e) => { const x = e.target.value; if (/^\d*\.?\d{0,2}$/.test(x)) setEdits((o) => ({ ...o, [`${p.id}|${t}|${k}`]: x })); }} />)}</div><label className="offered"><input type="checkbox" checked={sold(p.id, t)} aria-label={`${p.name}, ${label}, offered`} onChange={(e) => void offer(p, t, e.target.checked)} />Offered</label></td>)}</tr>)}</tbody>
        </table></div>
      </Card>
    );
  }}</Load>;
}

function Photos({ id }: { id: string }) {
  const { ask, run } = useShell();
  const [add, setAdd] = useState(false);
  const q = useQuery({ queryKey: ['photos', id], queryFn: () => get<{ id: string; image_url: string; type: string | null; approved: boolean | null; created_at: string }[]>(db.from('vendor_images').select('id, image_url, type, approved, created_at').eq('vendor_id', id).order('created_at', { ascending: false })) });
  const decide = (pid: string, approved: boolean) => run(async () => { await write(db.from('vendor_images').update({ approved }).eq('id', pid)); await audit(approved ? 'PHOTO_APPROVED' : 'PHOTO_HIDDEN', 'vendor', id); }, approved ? 'Photo is now shown to customers.' : 'Photo hidden.');
  const remove = async (pid: string) => { if ((await ask({ title: 'Remove this photo?', body: 'It is removed from the kitchen for good.', action: 'Remove photo', danger: true })) !== null) await run(async () => { await write(db.from('vendor_images').delete().eq('id', pid)); await audit('PHOTO_REMOVED', 'vendor', id); }, 'Photo removed.'); };
  return (
    <Card title="Photos" flush action={<Button small icon={Plus} onClick={() => setAdd(true)}>Add photo</Button>}>
      <Load q={q}>{(rows) => rows.length ? <Table rows={rows} rowKey={(p) => p.id} columns={[
        // eslint-disable-next-line @next/next/no-img-element
        { key: 'i', label: 'Photo', cell: (p) => <a href={p.image_url} target="_blank" rel="noreferrer"><img className="thumb" src={p.image_url} alt="Open full size" loading="lazy" /></a> }, { key: 'd', label: 'Added', cell: (p) => date(p.created_at) }, { key: 's', label: 'Status', cell: (p) => (p.approved ? <Badge tone="good">Shown</Badge> : <Badge tone="warn">Waiting</Badge>) },
      ]} actions={(p) => <><Button small onClick={() => void decide(p.id, !p.approved)}>{p.approved ? 'Hide' : 'Approve'}</Button><Button small icon={Trash2} aria-label="Remove photo" onClick={() => void remove(p.id)} /></>} /> : <Empty title="No photos">Photos sent by the kitchen appear here for approval.</Empty>}</Load>
      {add && <FormDialog title="Add photo" onClose={() => setAdd(false)} submit="Add photo" done="Photo added." fields={[{ name: 'image_url', label: 'Picture', type: 'image', required: true, folder: 'vendors' }]} onSubmit={async (v) => { await write(db.from('vendor_images').insert({ vendor_id: id, type: 'gallery', image_url: v.image_url, approved: true })); await audit('PHOTO_ADDED', 'vendor', id); }} />}
    </Card>
  );
}
function Payouts({ id, name }: { id: string; name: string }) {
  const [add, setAdd] = useState(false);
  const all = useQuery({ queryKey: ['kitchen-balance', id], queryFn: () => balance(id) });
  const q = useQuery({ queryKey: ['kitchen-payouts', id], queryFn: () => get<{ id: string; amount: number; payment_date: string; reference_id: string | null; notes: string | null }[]>(db.from('vendor_payouts').select('id, amount, payment_date, reference_id, notes').eq('vendor_id', id).order('payment_date', { ascending: false }).limit(200)) });
  return (
    <div className="stack">
    <Card title="Balance since the start"><Load q={all} rows={3}>{(b) => <Facts items={[["Kitchen's share", money(b.share)], ['Received from customers by UPI', `−${money(b.received)}`], ['Paid out by TIFBOX', `−${money(b.paid)}`], [b.left < 0 ? 'The kitchen owes TIFBOX' : 'To pay to the kitchen', <b key="b">{money(Math.abs(b.left))}</b>]]} />}</Load><p className="muted">The share counts whole orders when they are placed, also meals still to come. Cancelled orders are left out, so UPI money for them shows as owed by the kitchen.</p></Card>
    <Card title="Payouts" flush action={<Button small icon={Plus} onClick={() => setAdd(true)}>Record payout</Button>}>
      <Load q={q}>{(rows) => rows.length ? <Table rows={rows} rowKey={(p) => p.id} columns={[{ key: 'd', label: 'Paid on', cell: (p) => date(p.payment_date) }, { key: 'r', label: 'Reference', cell: (p) => p.reference_id ?? '–' }, { key: 'n', label: 'Note', cell: (p) => p.notes ?? '–' }, { key: 'a', label: 'Amount', right: true, cell: (p) => money(p.amount) }]} /> : <Empty title="No payouts recorded" />}</Load>
      {add && <PayoutDialog vendor={{ id, name }} onClose={() => setAdd(false)} />}
    </Card>
    </div>
  );
}
