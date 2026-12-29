'use client';
import { useQuery } from '@tanstack/react-query';
import { Ban, KeyRound, Pencil, Power } from 'lucide-react';
import Link from 'next/link';
import { useState } from 'react';
import { audit, db, get, readAll, write } from '@/lib/db';
import { addDays, date, dayStart, money, num, phone, time, today, weekday } from '@/lib/format';
import { mealGroup, slotName } from '@/lib/status';
import { ResetPassword, useAddedBy, useBlock } from '@/features/people';
import { riderPayload, useRiderFields } from '@/features/rider-form';
import { MealStatus, cashDue, isId, useId2, useKitchens, useZones, type Bill, type Named, type Person } from '@/features/shared';
import { Badge, Button, Card, Empty, Facts, Load, Note, PageHead } from '@/ui/controls';
import { FormDialog } from '@/ui/form';
import { Table, Two } from '@/ui/list';
import { useShell } from '@/ui/overlay';

interface Rider { id: string; full_name: string; phone: string | null; email: string | null; role: string; status: string | null; blocked_reason: string | null; is_on_duty: boolean | null; max_active_orders: number | null; assigned_areas: string[] | null; vendor_mapping: string[] | null; delivery_details: { zone_id?: string; vehicle_type?: string; license_number?: string } | null; created_at: string }
interface Drop { id: string; order_id: string | null; slot: string; status: string; pending_amount: number | null; person: Person | null; kitchen: Named | null; order: Bill | null }
interface Duty { id: string; date: string; start_time: string | null; end_time: string | null; status: string; session_km: number | null; system_cash_collected: number | null; manual_cash_submitted: number | null; cash_discrepancy_reason: string | null }
export default function RiderPage() {
  const id = useId2(), ok = isId(id), day = today();
  const { run } = useShell();
  const block = useBlock(), addedBy = useAddedBy(id), fields = useRiderFields(), kitchens = useKitchens(), zones = useZones();
  const [open, setOpen] = useState<'edit' | 'password' | null>(null);
  const q = useQuery({ queryKey: ['rider', id], enabled: ok, queryFn: () => get<Rider | null>(db.from('profiles').select('id, full_name, phone, email, role, status, blocked_reason, is_on_duty, max_active_orders, assigned_areas, vendor_mapping, delivery_details, created_at').eq('id', id).eq('role', 'delivery').maybeSingle()) });
  const drops = useQuery({ queryKey: ['rider-today', id, day], enabled: ok, refetchInterval: 60_000, queryFn: () => get<Drop[]>(db.from('meals_ledger').select('id, order_id, slot, status, pending_amount, person:profiles!user_id(full_name, phone), kitchen:vendors!vendor_id(name), order:orders!order_id(amount, payment_status, payment_method)').eq('delivery_partner_id', id).eq('delivery_date', day).order('slot').limit(300)) });
  const cash = useQuery({ queryKey: ['rider-cash', id, day], enabled: ok, queryFn: async () => {
    const { rows } = await readAll<{ amount: number; collected_at: string }>((a, b) => db.from('cash_collections').select('amount, collected_at').eq('delivery_partner_id', id).gte('collected_at', dayStart(addDays(day, -29))).order('id').range(a, b));
    const sum = (from: string) => rows.filter((r) => new Date(r.collected_at) >= new Date(dayStart(from))).reduce((s, r) => s + Number(r.amount), 0);
    return { today: sum(day), week: sum(addDays(day, -6)), month: sum(addDays(day, -29)) };
  } });
  const duty = useQuery({ queryKey: ['rider-duty', id], enabled: ok, queryFn: () => get<Duty[]>(db.from('duty_sessions').select('id, date, start_time, end_time, status, session_km, system_cash_collected, manual_cash_submitted, cash_discrepancy_reason').eq('delivery_partner_id', id).order('start_time', { ascending: false }).limit(30)) });
  if (!ok) return <Empty title="No rider chosen"><Link href="/riders/">See all riders</Link></Empty>;
  return (
    <Load q={q} rows={8}>{(r) => {
      if (!r) return <Empty title="This rider does not exist"><Link href="/riders/">See all riders</Link></Empty>;
      const names = (r.vendor_mapping ?? []).map((v) => kitchens.find((k) => k.value === v)?.label ?? 'Removed kitchen');
      return (
        <>
          <PageHead back={{ href: '/riders/', label: 'Riders' }} title={r.full_name} sub={<>{r.status === 'blocked' ? <Badge tone="bad">Blocked</Badge> : r.is_on_duty ? <Badge tone="good">On duty</Badge> : <Badge>Off duty</Badge>}<span>Since {date(r.created_at)}</span></>}>
            <Button icon={Power} onClick={() => void run(async () => { await write(db.from('profiles').update({ is_on_duty: !r.is_on_duty }).eq('id', id)); await audit('RIDER_DUTY_CHANGED', 'user', id, { on: !r.is_on_duty }); }, r.is_on_duty ? 'Rider is off duty.' : 'Rider is on duty.')}>{r.is_on_duty ? 'Set off duty' : 'Set on duty'}</Button>
            <Button icon={Pencil} onClick={() => setOpen('edit')}>Edit</Button>
          </PageHead>
          {r.status === 'blocked' && r.blocked_reason && <Note tone="bad">Blocked: {r.blocked_reason}</Note>}
          <div className="cols">
            <div className="stack">
              <Card title={`Today, ${weekday(day)}`} flush action={drops.data?.length ? <span className="muted">{drops.data.filter((d) => mealGroup(d.status).key === 'done').length} of {drops.data.length} delivered</span> : undefined}><Load q={drops}>{(rows) => rows.length ? <Table rows={rows} rowKey={(d) => d.id} href={(d) => `/orders/view/?id=${d.order_id}`} columns={[{ key: 'w', label: 'Customer', cell: (d) => <Two a={d.person?.full_name ?? 'Removed account'} b={phone(d.person?.phone)} /> }, { key: 's', label: 'Meal', cell: (d) => slotName(d.slot) }, { key: 'k', label: 'Kitchen', cell: (d) => d.kitchen?.name ?? '–' }, { key: 'c', label: 'Cash due', right: true, cell: (d) => (cashDue(d) ? money(cashDue(d)) : '–') }, { key: 't', label: 'Status', cell: (d) => <MealStatus value={d.status} /> }]} /> : <Empty title="No deliveries today" />}</Load></Card>
              <Card title="Duty record" flush><Load q={duty}>{(rows) => rows.length ? <Table rows={rows} rowKey={(d) => d.id} columns={[{ key: 'd', label: 'Day', cell: (d) => date(d.date) }, { key: 't', label: 'Time', cell: (d) => `${d.start_time ? time(d.start_time) : '–'} to ${d.end_time ? time(d.end_time) : 'now'}` }, { key: 'k', label: 'Distance', right: true, cell: (d) => (d.session_km ? `${num(d.session_km)} km` : '–') }, { key: 'c', label: 'Cash in app / handed in', right: true, cell: (d) => `${money(d.system_cash_collected)} / ${d.manual_cash_submitted == null ? '–' : money(d.manual_cash_submitted)}` }, { key: 'x', label: 'Difference explained', cell: (d) => d.cash_discrepancy_reason ?? '–' }]} /> : <Empty title="No duty recorded" />}</Load></Card>
            </div>
            <div className="stack">
              <Card title="Cash collected"><Load q={cash} rows={3}>{(c) => <Facts items={[['Today', money(c.today)], ['Last 7 days', money(c.week)], ['Last 30 days', money(c.month)]]} />}</Load></Card>
              <Card title="Details"><Facts items={[['Phone', phone(r.phone)], ['Sign-in email', r.email], ['Vehicle', r.delivery_details?.vehicle_type], ['Licence', r.delivery_details?.license_number], ['Zone', zones.find((z) => z.value === r.delivery_details?.zone_id)?.label], ['Areas', r.assigned_areas?.length ? r.assigned_areas.join(', ') : 'Any'], ['Kitchens', names.length ? names.join(', ') : 'Any'], ['Orders at once', r.max_active_orders], ['Added by', addedBy]]} /></Card>
              <Card title="Account access"><div className="page-actions">{r.email ? <Button small icon={KeyRound} onClick={() => setOpen('password')}>Set new password</Button> : <span className="muted">Signs in with a code</span>}<Button small icon={Ban} onClick={() => void block(r)}>{r.status === 'blocked' ? 'Unblock' : 'Block'}</Button></div></Card>
            </div>
          </div>
          {open === 'edit' && <FormDialog wide title="Edit rider" onClose={() => setOpen(null)} submit="Save" done="Rider saved." fields={fields} initial={{ ...r, ...r.delivery_details, assigned_areas: r.assigned_areas ?? [], vendor_mapping: r.vendor_mapping ?? [] }}
            onSubmit={async (v) => { await write(db.from('profiles').update({ full_name: v.full_name, phone: v.phone, ...riderPayload(v, r.delivery_details ?? {}), updated_at: new Date().toISOString() }).eq('id', id)); await audit('RIDER_UPDATED', 'user', id, { full_name: v.full_name }); }} />}
          {open === 'password' && <ResetPassword id={id} name={r.full_name} onClose={() => setOpen(null)} />}
        </>
      );
    }}</Load>
  );
}
