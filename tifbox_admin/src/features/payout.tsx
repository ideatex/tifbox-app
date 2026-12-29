'use client';
import { audit, currentAdminId, db, write } from '@/lib/db';
import { today } from '@/lib/format';
import { FormDialog } from '@/ui/form';
import { Note } from '@/ui/controls';
import { useKitchens } from './shared';

export function PayoutDialog({ vendor, onClose }: { vendor?: { id: string; name: string }; onClose: () => void }) {
  const kitchens = useKitchens();
  return <FormDialog title={vendor ? `Record payout to ${vendor.name}` : 'Record payout'} onClose={onClose} submit="Record payout" done="Payout recorded." initial={{ vendor: vendor?.id, day: today() }}
    note={<Note>This only records a payment you have already made. It does not send money.</Note>}
    fields={[
      ...(vendor ? [] : [{ name: 'vendor', label: 'Kitchen', type: 'select' as const, required: true, options: kitchens }]),
      { name: 'amount', label: 'Amount', type: 'money', required: true, min: 1, max: 1000000, half: true }, { name: 'day', label: 'Paid on', type: 'date', required: true, half: true, check: (v) => (String(v) > today() ? 'Choose today or earlier.' : null) },
      { name: 'reference', label: 'Bank or UPI reference', maxLength: 80 }, { name: 'notes', label: 'Note', type: 'area', maxLength: 300 },
    ]}
    onSubmit={async (v) => {
      const [row] = await write<{ id: string }>(db.from('vendor_payouts').insert({ vendor_id: vendor?.id ?? v.vendor, amount: v.amount, payment_date: v.day, reference_id: v.reference, notes: v.notes, created_by: currentAdminId() }));
      await audit('PAYOUT_RECORDED', 'vendor_payout', row.id, { vendor: vendor?.id ?? v.vendor, amount: v.amount, reference: v.reference });
    }} />;
}
