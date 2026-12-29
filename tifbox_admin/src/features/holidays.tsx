'use client';
import { useQuery } from '@tanstack/react-query';
import { CalendarOff } from 'lucide-react';
import { useState } from 'react';
import { rpc } from '@/lib/db';
import { addDays, daysBetween, plural, today } from '@/lib/format';
import { slotName } from '@/lib/status';
import { Badge, Button, Card, Empty, Load, Note } from '@/ui/controls';
import { FormDialog } from '@/ui/form';
import { Table, Two } from '@/ui/list';
import { useShell } from '@/ui/overlay';
import { days } from './holds';

interface Holiday { id: string; start_date: string; end_date: string; slots: string[]; reason: string; kitchens: number; meals: number; ended: boolean }
/** Days on which no kitchen delivers. A holiday is a hold at every kitchen, so plans move the same way. */
export function Holidays() {
  const { ask, run } = useShell();
  const [request, setRequest] = useState<string | null>(null);
  const q = useQuery({ queryKey: ['holidays'], queryFn: () => rpc<Holiday[]>('admin_holidays') });
  const end = async (h: Holiday) => {
    if (await ask({ title: `End “${h.reason}”?`, body: 'Meals that can go back to their own day do, starting tomorrow. The customers are told.', action: 'End holiday' }) !== null) await run(() => rpc('admin_end_holiday', { p_id: h.id }), 'Holiday ended.');
  };
  return (
    <Card title="Holidays" flush action={q.data && <Button small icon={CalendarOff} onClick={() => setRequest(crypto.randomUUID())}>Add holiday</Button>}>
      <Load q={q}>{(rows) => (rows.length ? <Table rows={rows} rowKey={(h) => h.id} columns={[
        { key: 'd', label: 'Days', cell: (h) => <Two a={days(h.start_date, h.end_date)} b={['lunch', 'dinner'].filter((x) => h.slots.includes(x)).map(slotName).join(' and ')} /> },
        { key: 'r', label: 'Reason', cell: (h) => h.reason },
        { key: 'k', label: 'Moved', cell: (h) => <Two a={plural(h.meals, 'meal')} b={plural(h.kitchens, 'kitchen')} /> },
        { key: 's', label: 'Status', cell: (h) => (h.ended ? <Badge>Over</Badge> : h.start_date <= today() ? <Badge tone="warn">Today</Badge> : <Badge tone="info">Planned</Badge>) },
      ]} actions={(h) => !h.ended && h.end_date > today() && <Button small onClick={() => void end(h)}>End</Button>} /> : <Empty title="No holidays">On a holiday no kitchen delivers. Customers cannot choose the day, and their meals move to the end of the plan.</Empty>)}</Load>
      {request && <FormDialog title="Add holiday" onClose={() => setRequest(null)} submit="Add holiday" done="Holiday added. The customers were told." initial={{ from: addDays(today(), 1), to: addDays(today(), 1), slots: ['lunch', 'dinner'] }}
        note={<Note>For all kitchens. Meals of these days move behind the last meal of each plan, and nobody loses a meal. To close one kitchen, use “Days without deliveries” on that kitchen.</Note>}
        fields={[
          { name: 'from', label: 'First day', type: 'date', required: true, half: true, check: (v) => (String(v) < today() ? 'Choose today or later.' : daysBetween(today(), String(v)) > 60 ? 'Choose a day within the next 60 days.' : null) },
          { name: 'to', label: 'Last day', type: 'date', required: true, half: true, check: (v, all) => (String(v) < String(all.from) ? 'This must not be before the first day.' : daysBetween(String(all.from), String(v)) >= 31 ? 'A holiday can last 31 days at most.' : null) },
          { name: 'slots', label: 'Meals', type: 'many', required: true, options: ['lunch', 'dinner'].map((v) => ({ value: v, label: slotName(v) })) },
          { name: 'reason', label: 'Name', required: true, minLength: 3, maxLength: 200, help: 'For example Diwali. Customers can read it.' },
        ]}
        onSubmit={(v) => rpc('admin_add_holiday', { p_id: request, p_start: v.from, p_end: v.to, p_slots: v.slots, p_reason: v.reason })} />}
    </Card>
  );
}
