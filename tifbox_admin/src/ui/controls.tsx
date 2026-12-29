'use client';
import Link from 'next/link';
import { Loader2, type LucideIcon } from 'lucide-react';
import { useEffect, useRef, type ButtonHTMLAttributes, type ReactNode } from 'react';
import type { Tone } from '@/lib/status';

export const cx = (...c: (string | false | null | undefined)[]) => c.filter(Boolean).join(' ');

type Look = 'primary' | 'plain' | 'quiet' | 'danger';
interface ButtonProps extends ButtonHTMLAttributes<HTMLButtonElement> { look?: Look; small?: boolean; icon?: LucideIcon; busy?: boolean }
export function Button({ look = 'plain', small, icon: Icon, busy, children, className, disabled, type = 'button', ...rest }: ButtonProps) {
  return (
    <button type={type} className={cx('btn', `btn-${look}`, small && 'btn-small', !children && 'btn-icon', className)} disabled={disabled || busy} aria-busy={busy || undefined} {...rest}>
      {busy ? <Loader2 className="spin" aria-hidden /> : Icon ? <Icon aria-hidden /> : null}
      {children}
    </button>
  );
}
export function ButtonLink({ href, look = 'plain', small, icon: Icon, children }: { href: string; look?: Look; small?: boolean; icon?: LucideIcon; children: ReactNode }) {
  return <Link href={href} className={cx('btn', `btn-${look}`, small && 'btn-small')}>{Icon && <Icon aria-hidden />}{children}</Link>;
}
export const Badge = ({ tone = 'neutral', children }: { tone?: Tone; children: ReactNode }) => <span className={`badge badge-${tone}`}>{children}</span>;

export function PageHead({ title, sub, back, children }: { title: ReactNode; sub?: ReactNode; back?: { href: string; label: string }; children?: ReactNode }) {
  return (
    <header className="page-head">
      <div>
        {back && <Link className="back" href={back.href}>‹ {back.label}</Link>}
        <h1>{title}</h1>
        {sub && <div className="page-sub">{sub}</div>}
      </div>
      {children && <div className="page-actions">{children}</div>}
    </header>
  );
}
export function Card({ title, action, children, flush, id }: { title?: ReactNode; action?: ReactNode; children: ReactNode; flush?: boolean; id?: string }) {
  return (
    <section className={cx('card', flush && 'card-flush')} id={id}>
      {(title || action) && <div className="card-head">{title && <h2>{title}</h2>}{action}</div>}
      {children}
    </section>
  );
}
export function Facts({ items }: { items: [string, ReactNode][] }) {
  return <dl className="facts">{items.map(([k, v]) => <div key={k}><dt>{k}</dt><dd>{v === null || v === undefined || v === '' ? '–' : v}</dd></div>)}</dl>;
}
export function Tabs<T extends string>({ items, value, onChange, label }: { items: { key: T; label: string; count?: number }[]; value: T; onChange: (key: T) => void; label: string }) {
  const row = useRef<HTMLDivElement>(null);
  useEffect(() => { const r = row.current, on = r?.querySelector<HTMLElement>('[aria-pressed=true]'); if (r && on) r.scrollLeft = on.offsetLeft - r.offsetLeft - 40; }, [value]);
  return (
    <div ref={row} className="tabs" role="group" aria-label={label}>
      {items.map((t) => (
        <button key={t.key} type="button" aria-pressed={t.key === value} onClick={() => onChange(t.key)}>
          {t.label}{t.count !== undefined && <span className="tab-count">{t.count}</span>}
        </button>
      ))}
    </div>
  );
}
export const Note = ({ tone = 'info', children }: { tone?: 'info' | 'warn' | 'bad'; children: ReactNode }) => <div className={`note note-${tone}`}>{children}</div>;
export const Loading = ({ rows = 4 }: { rows?: number }) => <div className="loading" role="status" aria-label="Loading">{Array.from({ length: rows }, (_, i) => <span key={i} />)}</div>;
export function Empty({ title, children }: { title: string; children?: ReactNode }) { return <div className="empty"><strong>{title}</strong>{children && <p>{children}</p>}</div>; }
export function Failed({ error, retry }: { error: Error; retry?: () => void }) {
  return <div className="empty" role="alert"><strong>This could not be loaded</strong><p>{error.message}</p>{retry && <Button small onClick={retry}>Try again</Button>}</div>;
}
/** One place for the three states of anything that loads. */
export function Load<T>({ q, children, rows }: { q: { data?: T; error: Error | null; isPending: boolean; refetch: () => unknown }; children: (data: T) => ReactNode; rows?: number }) {
  if (q.data !== undefined) return <>{children(q.data)}</>;
  if (q.error) return <Failed error={q.error} retry={() => void q.refetch()} />;
  return <Loading rows={rows} />;
}
export const Stars = ({ n }: { n: number }) => <span className="stars" role="img" aria-label={`${n} out of 5`}>{'★'.repeat(n)}<i>{'★'.repeat(5 - n)}</i></span>;
