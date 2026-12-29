import { db, readAll } from '@/lib/db';
import { kept } from './report-math';

/** What a kitchen earned, what customers paid it directly, and what TIFBOX paid. Adds up the same way as the kitchen app. */
export async function balance(id: string) {
  const [own, second, upi, paid] = await Promise.all([
    readAll<{ status: string; vendor_price: number | null }>((a, b) => db.from('order_shares').select('status, vendor_price').eq('vendor_id', id).order('id').range(a, b)),
    readAll<{ vendor_price: number | null; order: { status: string } }>((a, b) => db.from('delivery_shares').select('vendor_price, order:orders!order_id!inner(status, vendor_id)').eq('vendor_id', id).neq('order.vendor_id', id).order('order_id').order('slot').range(a, b)),
    readAll<{ amount: number }>((a, b) => db.from('payments').select('amount').eq('vendor_id', id).eq('status', 'captured').order('id').range(a, b)),
    readAll<{ amount: number }>((a, b) => db.from('vendor_payouts').select('amount').eq('vendor_id', id).order('id').range(a, b)),
  ]);
  const sum = (x: { amount: number }[]) => x.reduce((s, r) => s + Number(r.amount), 0);
  const share = [...own.rows, ...second.rows.map((r) => ({ status: r.order.status, vendor_price: r.vendor_price }))].filter(kept).reduce((s, o) => s + Number(o.vendor_price ?? 0), 0);
  const received = sum(upi.rows), out = sum(paid.rows);
  return { share, received, paid: out, left: share - received - out };
}
