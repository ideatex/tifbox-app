'use client';
import { clean, db, rpc } from '@/lib/db';
import { date, dayEnd, dayStart } from '@/lib/format';
import { useKitchens, type Named, type Person } from '@/features/shared';
import { Badge, Button, PageHead, Stars } from '@/ui/controls';
import { List, type Column } from '@/ui/list';
import { useShell } from '@/ui/overlay';

interface Row { id: string; rating: number; feedback: string | null; created_at: string; user_id: string; hidden?: boolean; person: Person | null; meal: { order_id: string | null; delivery_date: string; kitchen: Named | null; rider: Person | null } | null }
const COLUMNS: Column<Row>[] = [
  { key: 'w', label: 'Customer', cell: (r) => r.person?.full_name ?? 'Removed account', csv: (r) => r.person?.full_name }, { key: 'r', label: 'Rating', cell: (r) => <Stars n={r.rating} />, csv: (r) => r.rating, sort: 'rating' }, { key: 'f', label: 'Comment', cell: (r) => r.feedback ?? 'No comment', csv: (r) => r.feedback },
  { key: 'k', label: 'Kitchen', cell: (r) => r.meal?.kitchen?.name ?? '–', csv: (r) => r.meal?.kitchen?.name }, { key: 'd', label: 'Rider', cell: (r) => r.meal?.rider?.full_name ?? '–', csv: (r) => r.meal?.rider?.full_name }, { key: 't', label: 'Written', cell: (r) => date(r.created_at), csv: (r) => r.created_at, sort: 'created_at' },
  { key: 'h', label: 'In the app', cell: (r) => (r.hidden ? <Badge>Hidden</Badge> : <Badge tone="good">Shown</Badge>), csv: (r) => (r.hidden ? 'Hidden' : 'Shown') },
];
export default function Reviews() {
  const kitchens = useKitchens();
  const { ask, run } = useShell();
  const hide = async (r: Row) => {
    if (r.hidden) return void run(() => rpc('admin_hide_review', { p_review_id: r.id, p_hidden: false }), 'The review is shown in the app again.');
    const reason = await ask({ title: 'Hide this review?', body: 'Customers no longer see it, and it does not count in the kitchen’s rating. Use this for insults, private details or mistakes, not for honest bad reviews.', action: 'Hide review', danger: true, reason: 'Reason' });
    if (reason) await run(() => rpc('admin_hide_review', { p_review_id: r.id, p_hidden: true, p_reason: reason }), 'Review hidden.');
  };
  return (
    <>
      <PageHead title="Reviews" sub="Ratings that customers gave after a delivery. The app shows them on the kitchen page." />
      <List<Row> name="reviews" columns={COLUMNS} sort="created_at" search="Words in the comment" file="reviews" rowKey={(r) => r.id} href={(r) => (r.meal?.order_id ? `/orders/view/?id=${r.meal.order_id}` : `/customers/view/?id=${r.user_id}`)} empty="No reviews yet"
        filters={[{ key: 'stars', label: 'Rating', options: [{ value: 'low', label: '1 to 2 stars' }, { value: '3', label: '3 stars' }, { value: 'high', label: '4 to 5 stars' }] }, { key: 'kitchen', label: 'Kitchen', options: kitchens }, { key: 'from', label: 'From', type: 'date' }, { key: 'to', label: 'Until', type: 'date' }]}
        actions={(r) => <Button small onClick={() => void hide(r)}>{r.hidden ? 'Show' : 'Hide'}</Button>}
        load={async ({ search, filters: f, sort, up, from, to }) => {
          let q = db.from('meal_ratings').select(`id, rating, feedback, created_at, user_id, hidden, person:profiles!user_id(full_name), meal:meals_ledger!meal_id${f.kitchen ? '!inner' : ''}(order_id, delivery_date, vendor_id, kitchen:vendors!vendor_id(name), rider:profiles!delivery_partner_id(full_name))`, { count: 'exact' });
          if (clean(search)) q = q.ilike('feedback', `%${clean(search)}%`);
          if (f.stars === 'low') q = q.lte('rating', 2); else if (f.stars === 'high') q = q.gte('rating', 4); else if (f.stars) q = q.eq('rating', 3);
          if (f.kitchen) q = q.eq('meal.vendor_id', f.kitchen);
          if (f.from) q = q.gte('created_at', dayStart(f.from));
          if (f.to) q = q.lte('created_at', dayEnd(f.to));
          return q.order(sort, { ascending: up }).order('id').range(from, to);
        }} />
    </>
  );
}
