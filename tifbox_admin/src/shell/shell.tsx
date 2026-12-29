'use client';
import { useQuery } from '@tanstack/react-query';
import { LogOut, Menu, Search } from 'lucide-react';
import Link from 'next/link';
import { usePathname } from 'next/navigation';
import { useEffect, useRef, useState, type ReactNode } from 'react';
import { clean, count, db, get, idRange, personSearch, phoneText } from '@/lib/db';
import { phone, ref } from '@/lib/format';
import { ORDER } from '@/lib/status';
import { Button } from '@/ui/controls';
import { Dialog } from '@/ui/overlay';
import { NAV } from './nav';
import { useAdmin } from './session';

const newOrders = () => db.from('orders').select('id', { count: 'exact', head: true }).in('status', ORDER[0].values).or('order_type.is.null,order_type.eq.NORMAL');
const useCounts = () => useQuery({ queryKey: ['nav-counts'], refetchInterval: 60_000, queryFn: async () => {
  const [orders, payLater, support, upi] = await Promise.all([
    count(newOrders()),
    count(db.from('orders').select('id', { count: 'exact', head: true }).eq('credit_request_status', 'PENDING')),
    count(db.from('support_tickets').select('id', { count: 'exact', head: true }).eq('status', 'open')),
    count(db.from('payments').select('id', { count: 'exact', head: true }).eq('status', 'submitted')),
  ]);
  return { orders, payLater, support, upi };
} });

export function Shell({ children }: { children: ReactNode }) {
  const [open, setOpen] = useState(false);
  const { admin, signOut } = useAdmin();
  const path = usePathname().replace(/\/?$/, '/');
  const counts = useCounts();
  const main = useRef<HTMLElement>(null);
  const first = useRef(true);
  useEffect(() => {
    setOpen(false);
    const item = NAV.flatMap((g) => g.items).filter((i) => i.href !== '/' ? path.startsWith(i.href) : path === '/')[0];
    document.title = `${item?.label ?? 'Admin'} | TIFBOX Admin`;
    if (first.current) first.current = false; else main.current?.focus({ preventScroll: true });
  }, [path]);
  useEffect(() => { document.querySelector('.shell > .side [aria-current]')?.scrollIntoView({ block: 'nearest' }); }, [path]);
  const nav = (
    <div className="side">
      {/* eslint-disable-next-line @next/next/no-img-element */}
      <Link href="/" className="brand"><img src="/logo_word.webp" alt="TIFBOX" /> Admin</Link>
      <nav aria-label="Main">
        {NAV.map((g) => (
          <div key={g.title} className="nav-group"><span>{g.title}</span>
            {g.items.map(({ href, label, icon: Icon, count: key }) => {
              const on = href === '/' ? path === '/' : path.startsWith(href);
              const n = key ? counts.data?.[key] : 0;
              return <Link key={href} href={href} prefetch={false} aria-current={on ? 'page' : undefined} onClick={() => setOpen(false)}><Icon aria-hidden />{label}{n ? <span className="nav-count" aria-label={`${n} waiting`}>{n}</span> : null}</Link>;
            })}
          </div>
        ))}
      </nav>
    </div>
  );
  return (
    <>
      <a className="skip" href="#main">Skip to content</a>
      <div className="shell">
        {nav}
        <div>
          <div className="top">
            <Button className="menu" look="quiet" icon={Menu} aria-label="Open menu" onClick={() => setOpen(true)} />
            <Find />
            <div className="top-end"><span>{admin.full_name}<small>Admin</small></span><Button look="quiet" icon={LogOut} aria-label="Sign out" title="Sign out" onClick={() => void signOut()} /></div>
          </div>
          <main className="main" id="main" ref={main} tabIndex={-1} style={{ outline: 'none' }}>
            {children}
          </main>
        </div>
      </div>
      {open && <div className="nav-holder"><MobileNav onClose={() => setOpen(false)}>{nav}</MobileNav></div>}
    </>
  );
}
function MobileNav({ children, onClose }: { children: ReactNode; onClose: () => void }) {
  const holder = useRef<HTMLDivElement>(null);
  useEffect(() => { holder.current?.closest('dialog')?.classList.add('nav-dialog'); }, []);
  return <Dialog title="Menu" side onClose={onClose}><div ref={holder}>{children}</div></Dialog>;
}

/** Finds an order by its number, or a person or kitchen by name, phone or email. Press / to jump here. */
function Find() {
  const [text, setText] = useState('');
  const [term, setTerm] = useState('');
  const box = useRef<HTMLDivElement>(null);
  useEffect(() => { const h = setTimeout(() => setTerm(clean(text)), 300); return () => clearTimeout(h); }, [text]);
  useEffect(() => {
    const key = (e: KeyboardEvent) => { if (e.key === '/' && !(e.target as HTMLElement).closest('input, textarea, select, dialog')) { e.preventDefault(); box.current?.querySelector('input')?.focus(); } };
    const away = (e: PointerEvent) => { if (!box.current?.contains(e.target as Node)) setText(''); };
    document.addEventListener('keydown', key); document.addEventListener('pointerdown', away);
    return () => { document.removeEventListener('keydown', key); document.removeEventListener('pointerdown', away); };
  }, []);
  const q = useQuery({ queryKey: ['find', term], enabled: term.length > 1, queryFn: async () => {
    const range = idRange(term);
    const [orders, people, kitchens] = await Promise.all([
      range ? get<{ id: string; person: { full_name: string } | null }[]>(db.from('orders').select('id, person:profiles!user_id(full_name)').gte('id', range[0]).lte('id', range[1]).limit(5)) : [],
      get<{ id: string; full_name: string; phone: string | null; email: string | null; role: string }[]>(db.from('profiles').select('id, full_name, phone, email, role').in('role', ['customer', 'delivery']).or(personSearch(term)).limit(8)),
      get<{ id: string; name: string; area: string | null }[]>(db.from('vendors').select('id, name, area').is('deleted_at', null).or(`name.ilike.%${term}%,phone.ilike.%${phoneText(term)}%`).limit(5)),
    ]);
    return [
      ...orders.map((o) => ({ href: `/orders/view/?id=${o.id}`, a: `Order ${ref(o.id)}`, b: o.person?.full_name ?? '' })),
      ...people.map((p) => ({ href: p.role === 'delivery' ? `/riders/view/?id=${p.id}` : `/customers/view/?id=${p.id}`, a: p.full_name, b: `${p.role === 'delivery' ? 'Rider' : 'Customer'}, ${p.phone ? phone(p.phone) : p.email ?? ''}` })),
      ...kitchens.map((k) => ({ href: `/kitchens/view/?id=${k.id}`, a: k.name, b: `Kitchen, ${k.area ?? ''}` })),
    ];
  } });
  const show = text.trim().length > 1;
  return (
    <div className="find" ref={box} onKeyDown={(e) => { if (e.key === 'Escape') setText(''); }}>
      <label className="search"><Search aria-hidden /><span className="sr-only">Find an order, customer, kitchen or rider</span><input type="search" value={text} onChange={(e) => setText(e.target.value)} placeholder="Find an order, person or kitchen" /></label>
      {show && <div className="find-list">{q.error ? <p role="alert">{q.error.message}</p> : q.data?.length ? q.data.map((r) => <Link key={r.href} href={r.href} onClick={() => setText('')}><span>{r.a}</span><small>{r.b}</small></Link>) : <p role="status">{q.isFetching || term !== clean(text) ? 'Searching…' : 'Nothing found.'}</p>}</div>}
    </div>
  );
}
