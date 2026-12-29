'use client';
import { Plus, Trash2 } from 'lucide-react';
import { useState } from 'react';
import { audit, clean, db, write } from '@/lib/db';
import { date, dayEnd, dayOf, money, today } from '@/lib/format';
import { Badge, Button, PageHead } from '@/ui/controls';
import { FormDialog } from '@/ui/form';
import { List, type Column } from '@/ui/list';
import { useShell } from '@/ui/overlay';

interface Row { id: string; code: string; discount_type: string; value: number; max_discount: number | null; min_amount: number | null; expiry_date: string | null; usage_limit: number | null; used_count: number | null; created_at: string }
const state = (c: Row): [string, 'good' | 'neutral' | 'warn'] => (c.expiry_date && new Date(c.expiry_date) < new Date() ? ['Expired', 'neutral'] : c.usage_limit !== null && (c.used_count ?? 0) >= c.usage_limit ? ['Used up', 'warn'] : ['Working', 'good']);
const worth = (c: Row) => (c.discount_type === 'percentage' ? `${Number(c.value)}% off${c.max_discount ? `, up to ${money(c.max_discount)}` : ''}` : c.discount_type === 'free_delivery' ? 'Free delivery (gives nothing in the app)' : `${money(c.value)} off`);
const COLUMNS: Column<Row>[] = [
  { key: 'c', label: 'Code', cell: (c) => c.code, csv: (c) => c.code, sort: 'code' }, { key: 'w', label: 'Discount', cell: worth, csv: worth }, { key: 'm', label: 'Smallest order', right: true, cell: (c) => (Number(c.min_amount) ? money(c.min_amount) : 'Any'), csv: (c) => Number(c.min_amount ?? 0) },
  { key: 'u', label: 'Used', right: true, cell: (c) => `${c.used_count ?? 0}${c.usage_limit ? ` of ${c.usage_limit}` : ''}`, csv: (c) => c.used_count, sort: 'used_count' }, { key: 'e', label: 'Last day', cell: (c) => (c.expiry_date ? date(c.expiry_date) : 'No end'), csv: (c) => c.expiry_date, sort: 'expiry_date' }, { key: 's', label: 'Status', cell: (c) => <Badge tone={state(c)[1]}>{state(c)[0]}</Badge>, csv: (c) => state(c)[0] },
];
export default function Coupons() {
  const { ask, run } = useShell();
  const [edit, setEdit] = useState<Row | 'new' | null>(null);
  const remove = async (c: Row) => { if ((await ask({ title: `Remove ${c.code}?`, body: 'Customers can no longer use it. Orders that already used it keep the discount.', action: 'Remove coupon', danger: true })) !== null) await run(async () => { await write(db.from('coupons').delete().eq('id', c.id)); await audit('COUPON_REMOVED', 'coupon', c.id, { code: c.code }); }, 'Coupon removed.'); };
  return (
    <>
      <PageHead title="Coupons" sub="Customers type the code when they order in the app."><Button look="primary" icon={Plus} onClick={() => setEdit('new')}>Add coupon</Button></PageHead>
      <List<Row> name="coupons" columns={COLUMNS} sort="created_at" search="Code" file="coupons" rowKey={(c) => c.id} onOpen={setEdit} empty="No coupons yet"
        load={({ search, sort, up, from, to }) => { let q = db.from('coupons').select('*', { count: 'exact' }); if (clean(search)) q = q.ilike('code', `%${clean(search)}%`); return q.order(sort, { ascending: up }).order('id').range(from, to); }}
        actions={(c) => <Button small icon={Trash2} aria-label={`Remove ${c.code}`} onClick={() => void remove(c)} />} />
      {edit && <FormDialog title={edit === 'new' ? 'Add coupon' : `Edit ${edit.code}`} onClose={() => setEdit(null)} submit="Save" done="Coupon saved." initial={edit === 'new' ? { discount_type: 'flat' } : { ...edit, expiry_date: edit.expiry_date ? dayOf(edit.expiry_date) : null }}
        fields={[
          { name: 'code', label: 'Code', required: true, maxLength: 20, half: true, check: (v) => (/^[A-Za-z0-9]{3,20}$/.test(String(v)) ? null : 'Use 3 to 20 letters and numbers.') }, { name: 'discount_type', label: 'Type', type: 'select', required: true, half: true, options: [{ value: 'flat', label: 'Amount off' }, { value: 'percentage', label: 'Percent off' }, ...(edit !== 'new' && edit.discount_type === 'free_delivery' ? [{ value: 'free_delivery', label: 'Free delivery' }] : [])], help: edit !== 'new' && edit.discount_type === 'free_delivery' ? 'The app already delivers free, so this takes nothing off. Choose another type.' : undefined },
          { name: 'value', label: 'Discount', type: 'number', required: true, min: 1, half: true, show: (v) => v.discount_type !== 'free_delivery', check: (v, all) => (all.discount_type === 'percentage' && Number(v) > 100 ? 'A percentage cannot be more than 100.' : null) }, { name: 'max_discount', label: 'Never more than', type: 'money', min: 1, half: true, show: (v) => v.discount_type === 'percentage' },
          { name: 'min_amount', label: 'Smallest order', type: 'money', min: 0, half: true }, { name: 'usage_limit', label: 'Times it can be used', type: 'number', whole: true, min: 1, half: true, help: 'By all customers together. Empty means no limit.' }, { name: 'expiry_date', label: 'Last day', type: 'date', check: (v) => (edit === 'new' && String(v) < today() ? 'Choose today or later.' : null) },
        ]}
        onSubmit={async (v) => {
          const row = { ...v, code: v.code.toUpperCase(), value: v.value ?? 0, max_discount: v.max_discount ?? null, min_amount: v.min_amount ?? 0, expiry_date: v.expiry_date ? dayEnd(v.expiry_date) : null };
          const [r] = await write<{ id: string }>(edit === 'new' ? db.from('coupons').insert(row) : db.from('coupons').update(row).eq('id', edit.id));
          await audit(edit === 'new' ? 'COUPON_CREATED' : 'COUPON_UPDATED', 'coupon', r.id, { code: row.code });
        }} />}
    </>
  );
}
