'use client';
import { UserPlus } from 'lucide-react';
import { useRouter } from 'next/navigation';
import { useState } from 'react';
import { clean, db, personSearch } from '@/lib/db';
import { date, dayEnd, dayStart, money, phone } from '@/lib/format';
import { createCustomer } from '@/features/people';
import { Badge, Button, Note, PageHead } from '@/ui/controls';
import { FormDialog } from '@/ui/form';
import { List, Two, type Column } from '@/ui/list';

interface Row { id: string; full_name: string; phone: string | null; email: string | null; status: string | null; wallet_balance: number | null; created_at: string; plans: { count: number }[] }
const COLUMNS: Column<Row>[] = [
  { key: 'who', label: 'Customer', cell: (p) => <Two a={p.full_name} b={p.email ?? 'No email'} />, csv: (p) => p.full_name, sort: 'full_name' },
  { key: 'phone', label: 'Phone', cell: (p) => phone(p.phone), csv: (p) => p.phone },
  { key: 'plans', label: 'Plans bought', right: true, cell: (p) => p.plans[0]?.count ?? 0, csv: (p) => p.plans[0]?.count ?? 0 },
  { key: 'wallet', label: 'Wallet', right: true, cell: (p) => money(p.wallet_balance), csv: (p) => Number(p.wallet_balance ?? 0), sort: 'wallet_balance' },
  { key: 'since', label: 'Joined', cell: (p) => date(p.created_at), csv: (p) => p.created_at, sort: 'created_at' },
  { key: 'status', label: 'Status', cell: (p) => (p.status === 'blocked' ? <Badge tone="bad">Blocked</Badge> : p.status === 'deleted' ? <Badge>Closed</Badge> : <Badge tone="good">Active</Badge>), csv: (p) => p.status },
];
export default function Customers() {
  const [adding, setAdding] = useState(false);
  const router = useRouter();
  return (
    <>
      <PageHead title="Customers"><Button look="primary" icon={UserPlus} onClick={() => setAdding(true)}>Add customer</Button></PageHead>
      <List<Row> name="customers" columns={COLUMNS} sort="created_at" search="Name, phone or email" file="customers" rowKey={(p) => p.id} href={(p) => `/customers/view/?id=${p.id}`} empty="No customers yet"
        filters={[{ key: 'status', label: 'Status', options: [{ value: 'active', label: 'Active' }, { value: 'blocked', label: 'Blocked' }, { value: 'deleted', label: 'Closed' }] }, { key: 'from', label: 'Joined from', type: 'date' }, { key: 'to', label: 'Joined until', type: 'date' }]}
        load={({ search, filters: f, sort, up, from, to }) => {
          let q = db.from('profiles').select('id, full_name, phone, email, status, wallet_balance, created_at, plans:subscriptions!user_id(count)', { count: 'exact' }).eq('role', 'customer');
          if (clean(search)) q = q.or(personSearch(search));
          if (f.status) q = q.eq('status', f.status);
          if (f.from) q = q.gte('created_at', dayStart(f.from));
          if (f.to) q = q.lte('created_at', dayEnd(f.to));
          return q.order(sort, { ascending: up }).order('id').range(from, to);
        }} />
      {adding && <FormDialog title="Add a customer" onClose={() => setAdding(false)} submit="Add customer" done="Customer added. They can sign in to the app now."
        note={<Note>They sign in to the app with this number and a code. There is no password to hand over, and they do not register again.</Note>}
        fields={[{ name: 'full_name', label: 'Full name', required: true, maxLength: 80 }, { name: 'phone', label: 'Mobile number', type: 'tel', required: true, half: true, help: 'Must be their own phone.' }, { name: 'email', label: 'Email', type: 'email', maxLength: 120, half: true }]}
        onSubmit={async (v) => { const id = await createCustomer(v); router.push(`/customers/view/?id=${id}`); }} />}
    </>
  );
}
