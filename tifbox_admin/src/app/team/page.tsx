'use client';
import { KeyRound, UserPlus } from 'lucide-react';
import { useState } from 'react';
import { audit, clean, db, personSearch, write } from '@/lib/db';
import { date, dateTime, phone } from '@/lib/format';
import { PASSWORD, createPerson, ResetPassword, useBlock } from '@/features/people';
import { useAdmin } from '@/shell/session';
import { Badge, Button, PageHead } from '@/ui/controls';
import { useShell } from '@/ui/overlay';
import { FormDialog } from '@/ui/form';
import { List, Two, type Column } from '@/ui/list';

interface Row { id: string; full_name: string; email: string | null; phone: string | null; super_admin: boolean; status: string | null; created_at: string; last_login_at: string | null }
const COLUMNS: Column<Row>[] = [
  { key: 'n', label: 'Name', cell: (p) => <Two a={p.full_name} b={p.email} />, sort: 'full_name' }, { key: 'p', label: 'Phone', cell: (p) => phone(p.phone) }, { key: 'l', label: 'Last sign in', cell: (p) => (p.last_login_at ? dateTime(p.last_login_at) : 'Not recorded') }, { key: 'c', label: 'Added', cell: (p) => date(p.created_at), sort: 'created_at' }, { key: 's', label: 'Status', cell: (p) => (p.status === 'blocked' ? <Badge tone="bad">Blocked</Badge> : <Badge tone="good">Active</Badge>) }, { key: 'o', label: 'Role', cell: (p) => (p.super_admin ? <Badge tone="info">Owner</Badge> : 'Admin') },
];
export default function Team() {
  const { admin } = useAdmin();
  const block = useBlock();
  const { ask, run } = useShell();
  const owner = async (p: Row) => {
    const on = !p.super_admin;
    if ((await ask({ title: on ? `Make ${p.full_name} an owner?` : `Remove ${p.full_name} as owner?`, body: on ? 'They can then add, change and block every admin, including you.' : 'They stay an admin, but can no longer change other admins.', action: on ? 'Make owner' : 'Remove as owner', danger: true })) === null) return;
    await run(async () => { await write(db.from('profiles').update({ super_admin: on }).eq('id', p.id)); await audit(on ? 'OWNER_ADDED' : 'OWNER_REMOVED', 'user', p.id, {}); }, on ? 'They are an owner now.' : 'They are no longer an owner.');
  };
  const [adding, setAdding] = useState(false);
  const [reset, setReset] = useState<Row | null>(null);
  return (
    <>
      <PageHead title="Admin team" sub="Everyone here can use the whole panel. Only owners can add, change or block admins.">{admin.super_admin && <Button look="primary" icon={UserPlus} onClick={() => setAdding(true)}>Add admin</Button>}</PageHead>
      <List<Row> name="team" columns={COLUMNS} sort="created_at" up search="Name, email or phone" rowKey={(p) => p.id} empty="No admins"
        load={({ search, sort, up, from, to }) => { let q = db.from('profiles').select('id, full_name, email, phone, super_admin, status, created_at, last_login_at', { count: 'exact' }).eq('role', 'admin'); if (clean(search)) q = q.or(personSearch(search)); return q.order(sort, { ascending: up }).order('id').range(from, to); }}
        actions={(p) => <>{(p.id === admin.id || admin.super_admin) && <Button small icon={KeyRound} onClick={() => setReset(p)}>Set password</Button>}{p.id === admin.id ? <Badge>You</Badge> : admin.super_admin && <><Button small onClick={() => void owner(p)}>{p.super_admin ? 'Remove as owner' : 'Make owner'}</Button><Button small onClick={() => void block(p)}>{p.status === 'blocked' ? 'Unblock' : 'Block'}</Button></>}</>} />
      {adding && <FormDialog title="Add an admin" onClose={() => setAdding(false)} submit="Add admin" done="Admin added." fields={[{ name: 'full_name', label: 'Full name', required: true, maxLength: 80 }, { name: 'email', label: 'Email', type: 'email', required: true, half: true }, { name: 'phone', label: 'Mobile number', type: 'tel', half: true }, { ...PASSWORD, minLength: 10, help: 'At least 10 characters. Give it to them privately.' }]} onSubmit={(v) => createPerson('admin', v)} />}
      {reset && <ResetPassword id={reset.id} name={reset.full_name} minLength={10} onClose={() => setReset(null)} />}
    </>
  );
}
