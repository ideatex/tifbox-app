'use client';
import { db } from '@/lib/db';
import { date, money, titled } from '@/lib/format';
import { ownerFilter, type Person } from '@/features/shared';
import { Badge, PageHead } from '@/ui/controls';
import { List, type Column } from '@/ui/list';

interface Row { id: string; referrer_id: string; reward_amount: number | null; status: string | null; created_at: string; by: Person | null; friend: Person | null }
const COLUMNS: Column<Row>[] = [
  { key: 'b', label: 'Invited by', cell: (r) => r.by?.full_name ?? 'Removed account', csv: (r) => r.by?.full_name }, { key: 'f', label: 'New customer', cell: (r) => r.friend?.full_name ?? '–', csv: (r) => r.friend?.full_name }, { key: 'd', label: 'Joined', cell: (r) => date(r.created_at), csv: (r) => r.created_at, sort: 'created_at' },
  { key: 's', label: 'Status', cell: (r) => <Badge tone={r.status === 'pending' ? 'warn' : 'neutral'}>{titled(r.status ?? 'Not set')}</Badge>, csv: (r) => r.status }, { key: 'a', label: 'Reward', right: true, cell: (r) => money(r.reward_amount), csv: (r) => Number(r.reward_amount ?? 0), sort: 'reward_amount' },
];
export default function Referrals() {
  return (
    <>
      <PageHead title="Referrals" sub="Who invited whom. Rewards are not paid automatically: add them from the customer's page with Change wallet." />
      <List<Row> name="referrals" columns={COLUMNS} sort="created_at" search="Customer or phone" file="referrals" rowKey={(r) => r.id} href={(r) => `/customers/view/?id=${r.referrer_id}`} empty="No referrals yet"
        load={async ({ search, sort, up, from, to }) => {
          let q = db.from('referrals').select('id, referrer_id, reward_amount, status, created_at, by:profiles!referrer_id(full_name), friend:profiles!referee_id(full_name)', { count: 'exact' });
          if (search) { const s = await ownerFilter(search, 'referrer_id', null); if (!s) return null; q = q.or(`${s},${s.replace('referrer_id', 'referee_id')}`); }
          return q.order(sort, { ascending: up }).order('id').range(from, to);
        }} />
    </>
  );
}
