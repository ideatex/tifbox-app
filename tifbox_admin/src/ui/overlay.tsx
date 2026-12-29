'use client';
import { useQueryClient } from '@tanstack/react-query';
import { CheckCircle2, X, XCircle } from 'lucide-react';
import { createContext, useCallback, useContext, useEffect, useId, useMemo, useRef, useState, type ReactNode } from 'react';
import { explain } from '@/lib/db';
import { Button, cx } from './controls';

/** The browser's own modal dialog: it traps focus, closes on Escape and hides the page behind it from screen readers. */
export function Dialog({ title, onClose, children, side, wide, locked }: { title: string; onClose: () => void; children: ReactNode; side?: boolean; wide?: boolean; locked?: boolean }) {
  const box = useRef<HTMLDialogElement>(null);
  const id = useId();
  useEffect(() => {
    const d = box.current!;
    const before = document.activeElement as HTMLElement | null;
    if (!d.open) d.showModal();
    return () => { d.close(); before?.focus?.(); };
  }, []);
  return (
    <dialog ref={box} className={cx('dialog', side && 'dialog-side', wide && 'dialog-wide')} aria-labelledby={id}
      onCancel={(e) => { e.preventDefault(); if (!locked) onClose(); }}
      onMouseDown={(e) => { if (e.target === e.currentTarget && !locked && side) onClose(); }}>
      <div className="dialog-box">
        <div className="dialog-head"><h2 id={id}>{title}</h2><Button look="quiet" small icon={X} aria-label="Close" onClick={onClose} disabled={locked} /></div>
        {children}
      </div>
    </dialog>
  );
}

interface Ask { title: string; body?: ReactNode; action: string; danger?: boolean; reason?: string; reasonOptional?: boolean }
interface Toast { id: number; text: string; bad?: boolean }
interface Shell {
  say: (text: string, bad?: boolean) => void;
  /** Resolves to null when dismissed, otherwise to the reason typed ('' when none was asked for). */
  ask: (a: Ask) => Promise<string | null>;
  /** Runs a change, reports the result and refreshes what is on screen. Returns whether it worked. */
  run: (work: () => Promise<unknown>, done: string) => Promise<boolean>;
}
const Ctx = createContext<Shell | null>(null);
export const useShell = () => useContext(Ctx)!;

export function ShellProvider({ children }: { children: ReactNode }) {
  const client = useQueryClient();
  const [toasts, setToasts] = useState<Toast[]>([]);
  const [asking, setAsking] = useState<(Ask & { done: (v: string | null) => void }) | null>(null);
  const [reason, setReason] = useState('');
  const next = useRef(1);
  const drop = useCallback((id: number) => setToasts((t) => t.filter((x) => x.id !== id)), []);
  const say = useCallback((text: string, bad?: boolean) => {
    const id = next.current++;
    setToasts((t) => [...t.slice(-2), { id, text, bad }]);
    setTimeout(() => drop(id), bad ? 9000 : 4500);
  }, [drop]);
  const ask = useCallback((a: Ask) => new Promise<string | null>((done) => { setReason(''); setAsking({ ...a, done }); }), []);
  const run = useCallback(async (work: () => Promise<unknown>, done: string) => {
    try { await work(); say(done); return true; }
    catch (e) { say(explain(e).message, true); return false; }
    finally { void client.invalidateQueries(); }
  }, [client, say]);
  useEffect(() => {
    const f = () => say('The change was saved, but it could not be written to the activity log.', true);
    window.addEventListener('audit-failed', f);
    return () => window.removeEventListener('audit-failed', f);
  }, [say]);
  const value = useMemo(() => ({ say, ask, run }), [say, ask, run]);
  const answer = (v: string | null) => { asking?.done(v); setAsking(null); };
  return (
    <Ctx.Provider value={value}>
      {children}
      <div className="toasts" aria-live="polite">
        {toasts.map((t) => (
          <div key={t.id} className={cx('toast', t.bad && 'toast-bad')} role={t.bad ? 'alert' : undefined}>
            {t.bad ? <XCircle aria-hidden /> : <CheckCircle2 aria-hidden />}<span>{t.text}</span>
            <button type="button" aria-label="Dismiss" onClick={() => drop(t.id)}><X aria-hidden /></button>
          </div>
        ))}
      </div>
      {asking && (
        <Dialog title={asking.title} onClose={() => answer(null)}>
          <form onSubmit={(e) => { e.preventDefault(); answer(reason.trim()); }}>
            <div className="dialog-body">
              {asking.body && <div className="ask-body">{asking.body}</div>}
              {asking.reason && (
                <label className="field"><span>{asking.reason}{asking.reasonOptional && <em> (optional)</em>}</span>
                  <textarea rows={3} maxLength={300} required={!asking.reasonOptional} minLength={asking.reasonOptional ? undefined : 3} value={reason} onChange={(e) => setReason(e.target.value)} />
                </label>
              )}
            </div>
            <div className="dialog-foot"><Button onClick={() => answer(null)}>Go back</Button><Button type="submit" look={asking.danger ? 'danger' : 'primary'}>{asking.action}</Button></div>
          </form>
        </Dialog>
      )}
    </Ctx.Provider>
  );
}
