'use client';
import { useQuery } from '@tanstack/react-query';
import { audit, db, get, rpc, write } from '@/lib/db';
import { inIndia, PINCODE } from './kitchen-form';
import { placeText, type Place } from './shared';
import { FormDialog, type Field, type Values } from '@/ui/form';
import { Note } from '@/ui/controls';

export interface Address extends Place { id: string; type: string | null; is_default: boolean | null }
export const useAddresses = (person: string, on = true) => useQuery({ queryKey: ['person-records', person, 'addresses'], enabled: on, queryFn: () => get<Address[]>(db.from('addresses').select('id, type, details, landmark, locality, city, pincode, latitude, longitude, is_default').eq('user_id', person).order('is_default', { ascending: false }).limit(50)) });

export function AddressDialog({ person, address, onClose, first }: { person: string; address: Address | null; onClose: () => void; first: boolean }) {
  return <FormDialog wide title={address ? 'Edit address' : 'Add address'} onClose={onClose} submit="Save address" done="Address saved. The customer sees it in the app." initial={address ? { ...address } : { type: 'Home', city: 'Jaipur', is_default: first }}
    note={address ? <Note>Meals already planned for this address are delivered to the corrected one. To send a running order somewhere else, use “Change address” on the order.</Note> : undefined}
    fields={[
      { name: 'type', label: 'Name', required: true, maxLength: 30, half: true, help: 'Home, Work or Other.' }, { name: 'locality', label: 'Locality', maxLength: 80, half: true },
      { name: 'details', label: 'House, floor and street', required: true, maxLength: 200 }, { name: 'landmark', label: 'Landmark', maxLength: 100 },
      { name: 'city', label: 'City', required: true, maxLength: 60, half: true }, PINCODE,
      { name: 'latitude', label: 'Latitude', type: 'number', required: true, half: true, check: inIndia(6, 38), help: 'In Google Maps, press and hold the place to see both numbers.' }, { name: 'longitude', label: 'Longitude', type: 'number', required: true, half: true, check: inIndia(68, 98) },
      { name: 'is_default', label: 'Main address', type: 'check' },
    ]}
    onSubmit={async (v) => {
      const [row] = await write<{ id: string }>(address ? db.from('addresses').update({ ...v, updated_at: new Date().toISOString() }).eq('id', address.id) : db.from('addresses').insert({ ...v, user_id: person }));
      if (v.is_default) await get(db.from('addresses').update({ is_default: false }).eq('user_id', person).neq('id', row.id));
      await audit('ADDRESS_SAVED', 'user', person, { address: placeText(v as Place) });
    }} />;
}
/** For orders with lunch and dinner. The database keeps the two apart as soon as one of them is changed alone. */
export const FOR_MEALS: Field = { name: 'slot', label: 'For', type: 'select', required: true, options: [{ value: 'both', label: 'Lunch and dinner' }, { value: 'lunch', label: 'Only lunch' }, { value: 'dinner', label: 'Only dinner' }] };
export const forSlot = (v: Values) => (v.slot && v.slot !== 'both' ? { p_slot: v.slot } : {});
export function ChangeAddress({ order, person, choose, slot, onClose }: { order: string; person: string; choose: boolean; slot?: string; onClose: () => void }) {
  const list = useAddresses(person).data ?? [];
  return <FormDialog title="Change delivery address" onClose={onClose} initial={{ slot: slot ?? 'both' }} submit="Change address" done="Address changed. The customer, kitchen and rider see it now."
    note={<Note>Every meal chosen here that is not delivered yet goes to the new address. Add an address on the customer&apos;s page first if it is not in the list.</Note>}
    fields={[...(choose ? [FOR_MEALS] : []), { name: 'address', label: 'Address', type: 'select', required: true, options: list.map((a) => ({ value: a.id, label: `${a.type ?? 'Address'}: ${placeText(a)}` })) }]}
    onSubmit={(v) => rpc('admin_change_address', { p_order_id: order, p_address_id: v.address, ...forSlot(v) })} />;
}
