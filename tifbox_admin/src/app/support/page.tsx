'use client';
import Link from 'next/link';
import { useState } from 'react';
import { audit, clean, db, rpc, write } from '@/lib/db';
import { dateTime, titled } from '@/lib/format';
import { Badge, Facts, PageHead } from '@/ui/controls';
import { FormDialog } from '@/ui/form';
import { List, Two, type Column } from '@/ui/list';

interface Row { id: string; user_id: string | null; name: string; contact: string; topic: string; message: string; source: string; status: string; admin_note: string | null; created_at: string }
const STATUS = [{ value: 'open', label: 'New' }, { value: 'in_progress', label: 'Being handled' }, { value: 'closed', label: 'Closed' }];
const TOPICS = ['general', 'order', 'plan', 'delivery', 'payment', 'refund', 'kitchen', 'bulk', 'delete_account'].map((value) => ({ value, label: titled(value) }));
const label = (v: string) => STATUS.find((s) => s.value === v)?.label ?? v;
const COLUMNS: Column<Row>[] = [
  { key: 'who', label: 'From', cell: (t) => <Two a={t.name} b={t.contact} />, csv: (t) => t.name },
  { key: 'contact', label: 'Contact', cell: (t) => t.contact, csv: (t) => t.contact, minor: true },
  { key: 'topic', label: 'About', cell: (t) => titled(t.topic), csv: (t) => titled(t.topic) },
  { key: 'message', label: 'Message', cell: (t) => (t.message.length > 90 ? `${t.message.slice(0, 90)}…` : t.message), csv: (t) => t.message },
  { key: 'at', label: 'Received', cell: (t) => <Two a={dateTime(t.created_at)} b={t.source === 'app' ? 'App' : 'Website'} />, csv: (t) => t.created_at, sort: 'created_at' },
  { key: 'status', label: 'Status', cell: (t) => <Badge tone={t.status === 'open' ? 'warn' : t.status === 'closed' ? 'neutral' : 'info'}>{label(t.status)}</Badge>, csv: (t) => label(t.status) },
];
export default function Support() {
  const [t, setT] = useState<Row | null>(null);
  return (
    <>
      <PageHead title="Support" sub="Messages from the app and the website. Reply in the app, or by phone, WhatsApp or email." />
      <List<Row> name="support" columns={COLUMNS.filter((c) => c.key !== 'contact')} sort="created_at" search="Name, contact or message" file="support" rowKey={(r) => r.id} onOpen={setT} empty="No messages" emptyHelp="Messages sent from the app or website appear here."
        filters={[{ key: 'status', label: 'Status', options: STATUS }, { key: 'topic', label: 'About', options: TOPICS }]}
        load={({ search, filters: f, sort, up, from, to }) => {
          let q = db.from('support_tickets').select('*', { count: 'exact' });
          const s = clean(search);
          if (s) q = q.or(`name.ilike.%${s}%,contact.ilike.%${s}%,message.ilike.%${s}%`);
          if (f.status) q = q.eq('status', f.status);
          if (f.topic) q = q.eq('topic', f.topic);
          return q.order(sort, { ascending: up }).order('id').range(from, to);
        }} />
      {t && <FormDialog title={`${titled(t.topic)}: ${t.name}`} onClose={() => setT(null)} submit="Save" done="Saved." wide initial={{ status: t.status === 'open' ? 'in_progress' : t.status, admin_note: t.admin_note }}
        note={<div className="ask-body stack">
          <p style={{ whiteSpace: 'pre-wrap', overflowWrap: 'anywhere' }}>{t.message}</p>
          <Facts items={[['Contact', <a key="c" className="link" href={t.contact.includes('@') ? `mailto:${t.contact}` : `tel:${t.contact}`}>{t.contact}</a>], ['Received', dateTime(t.created_at)], ['Customer', t.user_id ? <Link key="u" className="link" href={`/customers/view/?id=${t.user_id}`}>Open their account</Link> : 'Not signed in']]} />
          {t.topic === 'delete_account' && t.user_id && <p>To do this, open their account and choose “Close account”. Cancel running orders and pay back any wallet money first.</p>}
        </div>}
        fields={[...(t.user_id ? [{ name: 'reply', label: 'Reply in the app', type: 'area' as const, maxLength: 500, help: 'Sent when you save. They find it under Notifications.' }] : []), { name: 'status', label: 'Status', type: 'select', required: true, options: STATUS }, { name: 'admin_note', label: 'Note for the team', type: 'area', maxLength: 1000, help: 'Customers do not see this.' }]}
        onSubmit={async ({ reply, ...v }) => { if (reply) { await rpc('admin_message_customer', { p_user_id: t.user_id, p_title: 'Reply from TIFBOX support', p_body: reply }); v.admin_note = [v.admin_note, `Replied in the app: ${reply}`].filter(Boolean).join('\n').slice(0, 1000); } await write(db.from('support_tickets').update({ ...v, updated_at: new Date().toISOString() }).eq('id', t.id)); await audit('SUPPORT_UPDATED', 'support_ticket', t.id, { status: v.status }); }} />}
    </>
  );
}
