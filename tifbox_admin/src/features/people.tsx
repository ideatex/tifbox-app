'use client';
import { useQuery } from '@tanstack/react-query';
import { audit, db, get, rpc, write, AppError } from '@/lib/db';
import { FormDialog, type Field, type Values } from '@/ui/form';
import { Note } from '@/ui/controls';
import { isId } from './shared';
import { useShell } from '@/ui/overlay';

export const PASSWORD: Field = { name: 'password', label: 'First password', type: 'password', required: true, minLength: 8, help: 'At least 8 characters. Give it to them privately and ask them to change it.' };

/** A customer needs a name and a number: they sign in with a code. The database checks both and refuses a number that is taken. */
export const createCustomer = (v: Values) => rpc<string>('admin_add_customer', { p_name: v.full_name, p_phone: v.phone, p_email: v.email });
/** Team accounts are made by the existing database function, then given their role and details. */
export async function createPerson(role: 'delivery' | 'admin', v: Values, extra: Values = {}) {
  if (v.phone && (await get<unknown[]>(db.from('profiles').select('id').ilike('phone', `%${v.phone}`).limit(1))).length) throw new AppError('This phone number is already used by another account.');
  const id = await rpc<string>('admin_create_user', { new_email: v.email, new_password: v.password, new_name: v.full_name, new_role: role });
  const saved = await write<{ role: string }>(db.from('profiles').update({ role, phone: v.phone ?? null, ...extra }).eq('id', id), 'id, role');
  if (saved[0].role !== role) throw new AppError('The account was made, but its role was not saved. Check it in the list before using it.');
  await audit('USER_CREATED', 'user', id, { role, email: v.email });
  return id;
}
/** The account that added this person. Empty for people who registered themselves. */
export const useAddedBy = (id: string) => useQuery({ queryKey: ['added-by', id], enabled: isId(id), queryFn: async () => {
  const p = await get<{ created_by_id: string | null } | null>(db.from('profiles').select('created_by_id').eq('id', id).maybeSingle());
  if (!p?.created_by_id) return null;
  const by = await get<{ full_name: string; role: string } | null>(db.from('profiles').select('full_name, role').eq('id', p.created_by_id).maybeSingle());
  if (by?.role !== 'vendor') return by && `${by.full_name} (TIFBOX)`;
  return (await get<{ name: string }[]>(db.from('vendors').select('name').eq('profile_id', p.created_by_id).limit(1)))[0]?.name ?? by.full_name;
} }).data;
export function ResetPassword({ id, name, minLength = 8, onClose }: { id: string; name: string; minLength?: number; onClose: () => void }) {
  return <FormDialog title="Set a new password" onClose={onClose} submit="Set password" done="New password saved." note={<Note tone="warn">{name} must use this password from now on. Their old one stops working and they are signed out everywhere.</Note>}
    fields={[{ ...PASSWORD, label: 'New password', minLength, help: `At least ${minLength} characters. Give it to them privately and ask them to change it.` }]} onSubmit={async (v) => { if (!(await rpc<boolean>('admin_reset_password', { target_user_id: id, new_password: v.password }))) throw new AppError('The password was not changed.'); }} />;
}
export function useBlock() {
  const { ask, run } = useShell();
  return async (p: { id: string; full_name: string; status: string | null }) => {
    if (p.status === 'blocked') { if ((await ask({ title: `Let ${p.full_name} back in?`, body: 'They can use their account again.', action: 'Unblock' })) !== null) await run(() => rpc('admin_unblock_user', { target_user_id: p.id }), 'Account unblocked.'); return; }
    const reason = await ask({ title: `Block ${p.full_name}?`, body: 'The app will stop them from ordering. Running orders are not cancelled.', action: 'Block account', danger: true, reason: 'Reason' });
    if (reason) await run(() => rpc('admin_block_user', { target_user_id: p.id, reason }), 'Account blocked.');
  };
}
