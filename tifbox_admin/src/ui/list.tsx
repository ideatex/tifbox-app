'use client';
import { keepPreviousData, useQuery } from '@tanstack/react-query';
import { ArrowDown, ArrowUp, Download, Search, SlidersHorizontal, X } from 'lucide-react';
import Link from 'next/link';
import { usePathname, useRouter, useSearchParams } from 'next/navigation';
import { useCallback, useEffect, useRef, useState, type ReactNode } from 'react';
import { explain, type DbError } from '@/lib/db';
import { download } from '@/lib/csv';
import { num, today } from '@/lib/format';
import { Button, Card, Empty, Failed, Loading, cx } from './controls';
import type { Option } from './form';
import { useShell } from './overlay';

/** Search, filters, sorting and page live in the address, so a view can be bookmarked, shared and returned to. */
export function useParams2() {
  const router = useRouter(), path = usePathname(), params = useSearchParams();
  const set = useCallback((changes: Record<string, string | null>) => {
    const p = new URLSearchParams(window.location.search);
    for (const [k, v] of Object.entries(changes)) if (v) p.set(k, v); else p.delete(k);
    const s = p.toString();
    router.replace(s ? `${path}?${s}` : path, { scroll: false });
  }, [router, path]);
  return { get: (k: string) => params.get(k) ?? '', set };
}

export interface Column<T> { key: string; label: string; cell: (row: T) => ReactNode; csv?: (row: T) => string | number | null | undefined; sort?: string; right?: boolean; main?: boolean; minor?: boolean }
export interface Filter { key: string; label: string; options?: Option[]; type?: 'date'; initial?: string }
export interface Ask { search: string; filters: Record<string, string>; sort: string; up: boolean; from: number; to: number }
interface Reply { data: unknown; error: DbError | null; count?: number | null }

interface ListProps<T> {
  name: string; columns: Column<T>[]; filters?: Filter[]; search?: string; sort: string; up?: boolean;
  /** Builds the query for one page. It must ask for an exact count. Return null when nothing can match. */
  load: (a: Ask) => PromiseLike<Reply | null> | null;
  rowKey: (row: T) => string; href?: (row: T) => string; onOpen?: (row: T) => void;
  empty: string; emptyHelp?: string; file?: string; size?: number; actions?: (row: T) => ReactNode;
}
/** Every table in the panel: the database searches, filters, sorts and pages, not the browser. */
export function List<T>({ name, columns, filters = [], search, sort, up = false, load, rowKey, href, onOpen, empty, emptyHelp, file, size = 25, actions }: ListProps<T>) {
  const { get, set } = useParams2();
  const { say } = useShell();
  const [exporting, setExporting] = useState(false);
  const [more, setMore] = useState(false);
  const page = Math.max(1, Number(get('page')) || 1);
  const sortKey = columns.some((c) => c.sort === get('sort')) ? get('sort') : sort;
  const rising = get('sort') ? get('dir') === 'up' : up;
  const chosen = Object.fromEntries(filters.map((f) => { const v = get(f.key); return [f.key, v === 'all' ? '' : v || f.initial || '']; }));
  const ask: Ask = { search: get('q'), filters: chosen, sort: sortKey, up: rising, from: (page - 1) * size, to: page * size - 1 };
  const fetchPage = async (a: Ask) => {
    const reply = await load(a);
    if (!reply) return { rows: [] as T[], total: 0 };
    const { data, error, count } = reply;
    if (error?.code === 'PGRST103') return { rows: [] as T[], total: 0 };
    if (error) throw explain(error);
    return { rows: data as T[], total: count ?? 0 };
  };
  const q = useQuery({ queryKey: ['list', name, ask], queryFn: () => fetchPage(ask), placeholderData: keepPreviousData, refetchInterval: 60_000 });
  const rows = q.data?.rows ?? [], total = q.data?.total ?? 0, pages = Math.max(1, Math.ceil(total / size));
  const filtered = Boolean(ask.search) || filters.some((f) => get(f.key));

  const save = async () => {
    setExporting(true);
    try {
      const out: T[] = [];
      for (let from = 0; from < 20_000; from += 1000) { const p = await fetchPage({ ...ask, from, to: from + 999 }); out.push(...p.rows); if (p.rows.length < 1000) break; }
      const cols = columns.filter((c) => c.csv);
      download(`tifbox-${file}-${today()}`, cols.map((c) => c.label), out.map((r) => cols.map((c) => c.csv!(r))));
      say(out.length >= 20_000 ? 'Saved the first 20,000 rows. Narrow the filters to get the rest.' : `Saved ${num(out.length)} rows.`);
    } catch (e) { say(explain(e).message, true); } finally { setExporting(false); }
  };

  return (
    <Card flush>
      {(search || filters.length > 0 || file) && (
        <div className={cx('bar', more && 'bar-more')} role="search">
          {search && <SearchBox key={name} value={ask.search} label={search} onChange={(v) => set({ q: v || null, page: null })} />}
          {filters.map((f) => (
            <label key={f.key} className="bar-field"><span>{f.label}</span>
              {f.type === 'date'
                ? <input type="date" value={chosen[f.key]} onChange={(e) => set({ [f.key]: e.target.value || (f.initial ? 'all' : null), page: null })} />
                : <select value={chosen[f.key]} onChange={(e) => set({ [f.key]: e.target.value || (f.initial ? 'all' : null), page: null })}><option value="">All</option>{f.options?.map((o) => <option key={o.value} value={o.value}>{o.label}</option>)}</select>}
            </label>
          ))}
          <div className="bar-end">
            {filters.length > 0 && <Button className="bar-toggle" small icon={SlidersHorizontal} aria-expanded={more} onClick={() => setMore(!more)}>Filters{filters.some((f) => get(f.key)) ? ' (on)' : ''}</Button>}
            {filtered && <Button small look="quiet" icon={X} onClick={() => set({ q: null, page: null, ...Object.fromEntries(filters.map((f) => [f.key, null])) })}>Clear</Button>}
            {file && <Button small icon={Download} busy={exporting} onClick={() => void save()}>Export</Button>}
          </div>
        </div>
      )}
      {q.error && !q.data ? <Failed error={q.error} retry={() => void q.refetch()} /> : q.isPending ? <Loading rows={8} /> : !rows.length ? (
        page > 1 ? <Empty title="This page is empty"><Button small onClick={() => set({ page: null })}>Go to the first page</Button></Empty>
          : <Empty title={filtered ? 'Nothing matches' : empty}>{filtered ? 'Try a different search or clear the filters.' : emptyHelp}</Empty>
      ) : (
        <Table columns={columns} rows={rows} rowKey={rowKey} href={href} onOpen={onOpen} actions={actions} stale={q.isPlaceholderData}
          sort={{ key: sortKey, up: rising, onSort: (k) => set({ sort: k, dir: k === sortKey && rising ? 'down' : k === sortKey ? 'up' : 'down', page: null }) }} />
      )}
      {total > 0 && (
        <div className="pager">
          <span aria-live="polite">{num(ask.from + 1)}–{num(Math.min(total, ask.to + 1))} of {num(total)}</span>
          {pages > 1 && <div><Button small disabled={page <= 1} onClick={() => set({ page: page === 2 ? null : String(page - 1) })}>Previous</Button><Button small disabled={page >= pages} onClick={() => set({ page: String(page + 1) })}>Next</Button></div>}
        </div>
      )}
    </Card>
  );
}

function SearchBox({ value, onChange, label }: { value: string; onChange: (v: string) => void; label: string }) {
  const [t, setT] = useState(value);
  const sent = useRef(value);
  useEffect(() => { if (value !== sent.current) { sent.current = value; setT(value); } }, [value]);
  useEffect(() => {
    if (t === sent.current) return;
    const h = setTimeout(() => { sent.current = t; onChange(t); }, 350);
    return () => clearTimeout(h);
  }, [t, onChange]);
  return <label className="search"><Search aria-hidden /><span className="sr-only">{label}</span><input type="search" value={t} placeholder={label} onChange={(e) => setT(e.target.value)} /></label>;
}

interface TableProps<T> { columns: Column<T>[]; rows: T[]; rowKey: (row: T) => string; href?: (row: T) => string; onOpen?: (row: T) => void; actions?: (row: T) => ReactNode; stale?: boolean; sort?: { key: string; up: boolean; onSort: (key: string) => void }; foot?: ReactNode }
/** On a phone each row becomes a small card, using the column names as labels. */
export function Table<T>({ columns, rows, rowKey, href, onOpen, actions, stale, sort, foot }: TableProps<T>) {
  return (
    <div className={cx('table-wrap', stale && 'stale')} tabIndex={-1}>
      <table className="table">
        <thead><tr>
          {columns.map((c) => {
            const on = sort && c.sort === sort.key;
            return (
              <th key={c.key} scope="col" className={cx(c.right && 'right', c.minor && 'minor')} aria-sort={on ? (sort.up ? 'ascending' : 'descending') : undefined}>
                {c.sort && sort ? <button type="button" onClick={() => sort.onSort(c.sort!)}>{c.label}{on && (sort.up ? <ArrowUp aria-hidden /> : <ArrowDown aria-hidden />)}</button> : c.label}
              </th>
            );
          })}
          {actions && <th scope="col"><span className="sr-only">Actions</span></th>}
        </tr></thead>
        <tbody>
          {rows.map((r) => (
            <tr key={rowKey(r)}>
              {columns.map((c, i) => {
                const main = c.main ?? i === 0;
                const inner = c.cell(r);
                return (
                  <td key={c.key} data-label={c.label} className={cx(c.right && 'right', c.minor && 'minor', main && 'main')}>
                    {main && href ? <Link href={href(r)}>{inner}</Link> : main && onOpen ? <button type="button" className="link" onClick={() => onOpen(r)}>{inner}</button> : inner}
                  </td>
                );
              })}
              {actions && <td className="row-actions">{actions(r)}</td>}
            </tr>
          ))}
        </tbody>
        {foot && <tfoot>{foot}</tfoot>}
      </table>
    </div>
  );
}
/** A name with a smaller line under it. */
export const Two = ({ a, b }: { a: ReactNode; b?: ReactNode }) => <span className="two"><b>{a}</b>{b && <small>{b}</small>}</span>;
