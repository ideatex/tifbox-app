'use client';
import { rpc } from '@/lib/db';
import { mealGroup, slotName, canCancelMeal, nextSteps } from '@/lib/status';
import { money, weekday } from '@/lib/format';
import { useKitchens, useRiders } from './shared';
import { FormDialog } from '@/ui/form';
import { Note } from '@/ui/controls';

export interface MealRef { id: string; order_id: string | null; status: string | null; delivery_date: string; slot: string | null; vendor_id: string | null; delivery_partner_id: string | null }
const finished = (m: MealRef) => ['done', 'ended'].includes(mealGroup(m.status).key);
const canPay = (m: MealRef, due: number) => mealGroup(m.status).key === 'done' && due > 0 && Boolean(m.delivery_partner_id);
export const canChange = (m: MealRef, due = 0) => nextSteps(m.status).length > 0 || !finished(m) || canPay(m, due);

/** One database function moves the meal, its order and the customer's alert together. */
export function MealDialog({ meal, onClose, due = 0 }: { meal: MealRef; onClose: () => void; due?: number }) {
  const kitchens = useKitchens(), riders = useRiders();
  const steps = nextSteps(meal.status), pay = canPay(meal, due), free = !meal.order_id;
  const actions = [
    ...steps.map((s) => ({ value: s.value, label: s.label })),
    ...(pay ? [{ value: 'CASH', label: 'Enter cash the rider already collected' }] : []),
    ...(!finished(meal) ? [{ value: 'ASSIGN', label: free ? 'Change the kitchen or rider' : 'Change the rider for this meal only' }] : []),
    ...(canCancelMeal(meal.status) ? [{ value: 'CANCELLED', label: 'Cancel this meal' }] : []),
  ];
  return (
    <FormDialog title={`${slotName(meal.slot)}, ${weekday(meal.delivery_date)}`} onClose={onClose} submit="Save" done="Saved. The app shows it at once."
      note={due ? <Note tone="warn">{money(due)} is still to be collected. Marking the meal as delivered does not record a payment.{!pay && ' The rider does that when collecting.'}</Note> : undefined}
      initial={{ status: pay ? 'CASH' : actions[0]?.value, vendor: meal.vendor_id, rider: meal.delivery_partner_id, amount: due, method: 'cash' }}
      fields={[
        { name: 'status', label: 'New status or change', type: 'select', required: true, options: actions },
        { name: 'vendor', label: 'Kitchen', type: 'select', required: true, options: kitchens, show: (v) => v.status === 'ASSIGN' && free },
        { name: 'rider', label: 'Rider', type: 'select', options: riders, show: (v) => v.status === 'ASSIGN', help: free ? undefined : 'The other days keep their rider. To move the whole order, use “Change kitchen or rider” on the order.' },
        { name: 'amount', label: 'Amount collected', type: 'money', required: true, min: 1, max: due, half: true, show: (v) => v.status === 'CASH' },
        { name: 'method', label: 'Paid by', type: 'select', required: true, half: true, options: [{ value: 'cash', label: 'Cash' }, { value: 'upi', label: 'UPI' }], show: (v) => v.status === 'CASH' },
        { name: 'reference', label: 'Why it is entered here', required: true, minLength: 3, maxLength: 100, show: (v) => v.status === 'CASH', help: 'Only for money the rider has already collected and forgot to enter. It counts as the rider’s collection.' },
        { name: 'reason', label: 'Reason', type: 'area', maxLength: 300, required: true, minLength: 3, show: (v) => v.status === 'CANCELLED', help: 'Kept in the order history.' },
      ]}
      onSubmit={(v) => {
        if (v.status === 'ASSIGN') return rpc('admin_assign_meal', { p_meal_id: meal.id, p_rider: v.rider, p_vendor_id: free ? v.vendor : null });
        if (v.status === 'CASH') return rpc('submit_cash_collection', { p_meal_id: meal.id, p_collected_amount: v.amount, p_payment_method: v.method, p_reference_id: `Admin: ${v.reference}` });
        return rpc('panel_set_meal_status', { p_meal_id: meal.id, p_status: v.status, p_reason: v.reason ?? null });
      }} />
  );
}
