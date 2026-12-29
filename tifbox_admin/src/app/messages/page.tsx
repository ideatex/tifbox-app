'use client';
import { useQuery } from '@tanstack/react-query';
import { useState } from 'react';
import { count, db, get, rpc } from '@/lib/db';
import { dateTime, dayStart, plural, today } from '@/lib/format';
import type { Person } from '@/features/shared';
import { Card, Empty, Load, PageHead } from '@/ui/controls';
import { Form, type Values } from '@/ui/form';
import { Table } from '@/ui/list';
import { useShell } from '@/ui/overlay';
import { AppError } from '@/lib/db';

interface Sent { id: string; created_at: string; details: { title?: string; audience?: string; recipients?: number } | null; by: Person | null }
export default function Messages() {
  const { ask, say } = useShell();
  const [round, setRound] = useState(0);
  const sent = useQuery({ queryKey: ['messages'], queryFn: () => get<Sent[]>(db.from('audit_logs').select('id, created_at, details, by:profiles!admin_id(full_name)').eq('action', 'NOTIFICATION_SENT').order('created_at', { ascending: false }).limit(50)) });
  const send = async (v: Values) => {
    const n = v.audience === 'all' ? await count(db.from('profiles').select('id', { count: 'exact', head: true }).eq('role', 'customer').eq('status', 'active')) : await count(db.from('subscriptions').select('id', { count: 'exact', head: true }).eq('status', 'active').gte('expiry_date', dayStart(today())));
    const ok = await ask({ title: 'Send this message?', body: <><p><strong>{v.title}</strong></p><p>{v.body}</p><p className="muted">It goes to {v.audience === 'all' ? `about ${plural(n, 'customer')}` : `customers with ${plural(n, 'running plan')}`} and cannot be taken back.</p></>, action: 'Send message' });
    if (ok === null) throw new AppError('Not sent. You can still change the message.');
    const reached = await rpc<number>('admin_send_notification', { p_title: v.title, p_body: v.body, p_audience: v.audience, p_kind: v.kind });
    say(`Sent to ${plural(reached, 'customer')}.`);
    setRound((x) => x + 1);
  };
  return (
    <>
      <PageHead title="App messages" sub="Messages appear in the app under Notifications. Order updates are sent automatically." />
      <div className="half-cols">
        <Card title="New message"><Form key={round} submit="Check and send" done={null} initial={{ audience: 'all', kind: 'general' }} onSubmit={send} fields={[
          { name: 'title', label: 'Title', required: true, maxLength: 120 }, { name: 'body', label: 'Message', type: 'area', required: true, maxLength: 600 },
          { name: 'audience', label: 'Send to', type: 'select', required: true, half: true, options: [{ value: 'all', label: 'All customers' }, { value: 'active_plan', label: 'Customers with a running plan' }] }, { name: 'kind', label: 'Type', type: 'select', required: true, half: true, options: [{ value: 'general', label: 'News' }, { value: 'offer', label: 'Offer' }] },
        ]} /></Card>
        <Card title="Sent" flush><Load q={sent}>{(rows) => rows.length ? <Table rows={rows} rowKey={(m) => m.id} columns={[{ key: 't', label: 'Message', cell: (m) => m.details?.title ?? '–' }, { key: 'w', label: 'Sent', cell: (m) => dateTime(m.created_at) }, { key: 'n', label: 'Reached', right: true, cell: (m) => m.details?.recipients ?? '–' }, { key: 'b', label: 'By', cell: (m) => m.by?.full_name ?? '–' }]} /> : <Empty title="Nothing sent yet" />}</Load></Card>
      </div>
    </>
  );
}
