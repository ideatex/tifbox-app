'use client';
import { useQuery } from '@tanstack/react-query';
import { useSearchParams } from 'next/navigation';
import { clean, db, findPeople, get, idRange } from '@/lib/db';
import { MEAL, PAYMENT, mealGroup, orderGroup } from '@/lib/status';
import { Badge } from '@/ui/controls';

export interface Person { id?: string; full_name: string | null; phone: string | null; email?: string | null }
export interface Named { name: string | null }
export const PERSON = 'id, full_name, phone';

const opts = (key: string, load: () => Promise<{ value: string; label: string }[]>) => ({ queryKey: ['options', key], queryFn: load, staleTime: 60_000 });
export const useKitchens = () => useQuery(opts('kitchens', async () => (await get<{ id: string; name: string; is_active: boolean }[]>(db.from('vendors').select('id, name, is_active').is('deleted_at', null).order('name'))).map((v) => ({ value: v.id, label: v.is_active ? v.name : `${v.name} (off)` })))).data ?? [];
export const useRiders = () => useQuery(opts('riders', async () => (await get<{ id: string; full_name: string; is_on_duty: boolean | null }[]>(db.from('profiles').select('id, full_name, is_on_duty').eq('role', 'delivery').eq('status', 'active').order('full_name'))).map((r) => ({ value: r.id, label: r.is_on_duty ? r.full_name : `${r.full_name} (off duty)` })))).data ?? [];
export const usePlans = () => useQuery(opts('plans', async () => (await get<{ id: string; name: string; is_active: boolean }[]>(db.from('plans').select('id, name, is_active').order('price'))).map((p) => ({ value: p.id, label: p.is_active === false ? `${p.name} (off)` : p.name })))).data ?? [];
export const useZones = () => useQuery(opts('zones', async () => (await get<{ id: string; name: string }[]>(db.from('zones').select('id, name').order('name'))).map((z) => ({ value: z.id, label: z.name })))).data ?? [];

export const useId2 = () => useSearchParams().get('id') ?? '';
export const isId = (v: string) => /^[0-9a-f]{8}-([0-9a-f]{4}-){3}[0-9a-f]{12}$/i.test(v);

/** Filter text for "belongs to someone matching this, or has this number". Null means nothing can match. */
export async function ownerFilter(text: string, column = 'user_id', idColumn: string | null = 'id'): Promise<string | null> {
  const range = idColumn ? idRange(text) : null;
  const people = clean(text).length > 1 ? await findPeople(text) : [];
  const parts = [range && `and(${idColumn}.gte.${range[0]},${idColumn}.lte.${range[1]})`, people.length && `${column}.in.(${people.join(',')})`].filter(Boolean);
  return parts.length ? parts.join(',') : null;
}
export const mealValues = (...keys: string[]) => MEAL.filter((g) => keys.includes(g.key)).flatMap((g) => g.values);
export const MealStatus = ({ value }: { value: string | null }) => { const g = mealGroup(value); return <Badge tone={g.tone}>{(value ?? '').toLowerCase().includes('return') || value === 'box_collected' ? 'Box returned' : g.label}</Badge>; };

export interface Bill { amount: number; payment_status: string; payment_method: string | null }
/** What the rider has to collect with this meal, worked out as the rider's own screen does it. */
export function cashDue(m: { status: string | null; pending_amount: number | null; order: Bill | null }): number {
  if (mealGroup(m.status).key === 'ended') return 0;
  const pending = Number(m.pending_amount ?? 0);
  if (!m.order) return pending;
  if (!['PENDING', 'PARTIAL'].includes(m.order.payment_status)) return 0;
  return pending || (m.order.payment_status === 'PENDING' && (m.order.payment_method ?? '').toLowerCase() === 'cod' ? Number(m.order.amount) : 0);
}
export interface Place { details: string; landmark?: string | null; locality: string | null; city?: string | null; pincode: string | null; latitude?: number | null; longitude?: number | null }
export const PLACE_COLUMNS = 'details, landmark, locality, city, pincode, latitude, longitude';
export const placeText = (a: Place | null | undefined) => (a ? [a.details, a.landmark, a.locality, a.city, a.pincode].filter(Boolean).join(', ') : '');
export const MapLink = ({ a }: { a: Place | null | undefined }) => a?.latitude ? <a className="link" target="_blank" rel="noreferrer" href={`https://www.google.com/maps?q=${a.latitude},${a.longitude}`}>Open map</a> : null;
export const OrderStatus = ({ value }: { value: string | null }) => { const g = orderGroup(value); return <Badge tone={g.tone}>{g.label}</Badge>; };
export const PayStatus = ({ value }: { value: string | null }) => { const p = PAYMENT[value ?? '']; return p ? <Badge tone={p.tone}>{p.label}</Badge> : <span>–</span>; };
export const payMethod = (v: string | null) => ({ cod: 'Cash on delivery', cash: 'Cash', upi: 'UPI', bank: 'Bank', wallet: 'Wallet', credit: 'Pay later' } as Record<string, string>)[(v ?? '').toLowerCase()] ?? (v || '–');
