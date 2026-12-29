'use client';
import { useQueryClient } from '@tanstack/react-query';
import { createContext, useContext, useEffect, useRef, useState, type FormEvent, type ReactNode } from 'react';
import { configured, db, explain, setAdminId } from '@/lib/db';
import { Button, Note } from '@/ui/controls';

export interface Admin { id: string; full_name: string; email: string | null; super_admin: boolean }
const LAST_USED = 'tifbox-admin-used', IDLE_LIMIT = 2 * 60 * 60_000;
const Ctx = createContext<{ admin: Admin; signOut: () => Promise<void> } | null>(null);
export const useAdmin = () => useContext(Ctx)!;

/** Uses the existing Supabase accounts. This only decides what to show: the database checks every request by itself. */
export function SessionGate({ children }: { children: ReactNode }) {
  const [userId, setUserId] = useState<string | null | undefined>(undefined);
  const [admin, setAdmin] = useState<Admin | null>(null);
  const [message, setMessage] = useState('');
  const [round, setRound] = useState(0);
  const client = useQueryClient();
  const who = useRef<string | null | undefined>(undefined);

  useEffect(() => {
    // Only the id is stored here. Calling Supabase inside this callback would block it.
    const { data } = db.auth.onAuthStateChange((_event, session) => {
      const id = session?.user.id ?? null;
      if (who.current !== id) { who.current = id; client.clear(); setAdmin(null); setAdminId(null); }
      setUserId(id);
    });
    return () => data.subscription.unsubscribe();
  }, [client]);

  useEffect(() => {
    if (!userId) return;
    let live = true;
    void (async () => {
      const { data, error } = await db.from('profiles').select('id, full_name, email, role, status, is_active, super_admin').eq('id', userId).maybeSingle();
      if (!live) return;
      if (error) { setMessage(explain(error).message); return; }
      if (data?.role === 'admin' && (data.status ?? 'active') === 'active' && data.is_active !== false) { setAdminId(data.id); setMessage(''); setAdmin(data as Admin); return; }
      setMessage(data?.role === 'admin' ? 'This admin account is switched off.' : 'This account is not an admin account.');
      await db.auth.signOut({ scope: 'local' });
    })();
    return () => { live = false; };
  }, [userId, round]);

  // A forgotten open panel signs itself out. The time is shared by all tabs of this browser.
  const signedIn = Boolean(admin);
  useEffect(() => {
    if (!signedIn) return;
    const touch = () => localStorage.setItem(LAST_USED, String(Date.now()));
    const check = () => {
      const last = Number(localStorage.getItem(LAST_USED));
      if (last && Date.now() - last > IDLE_LIMIT) { localStorage.removeItem(LAST_USED); setMessage('You were signed out because the panel was not used for two hours.'); void db.auth.signOut({ scope: 'local' }); }
    };
    check();
    if (!localStorage.getItem(LAST_USED)) touch();
    let wrote = 0;
    const used = () => { if (Date.now() - wrote > 30_000) { wrote = Date.now(); check(); touch(); } };
    const timer = setInterval(check, 60_000);
    for (const e of ['pointerdown', 'keydown'] as const) window.addEventListener(e, used);
    return () => { clearInterval(timer); for (const e of ['pointerdown', 'keydown'] as const) window.removeEventListener(e, used); };
  }, [signedIn]);

  if (!configured) return <Gate><h1>Connection settings are missing</h1><p className="muted">Add NEXT_PUBLIC_SUPABASE_URL and NEXT_PUBLIC_SUPABASE_ANON_KEY, then build the panel again.</p></Gate>;
  if (admin && userId === admin.id) return <Ctx.Provider value={{ admin, signOut: async () => { localStorage.removeItem(LAST_USED); await db.auth.signOut({ scope: 'local' }); } }}>{children}</Ctx.Provider>;
  if (userId === undefined || (userId && !message)) return <Gate><p className="muted" role="status">Opening the panel…</p></Gate>;
  if (userId) return <Gate><h1>The panel could not open</h1><p className="muted">{message}</p><Button look="primary" onClick={() => { setMessage(''); setRound((n) => n + 1); }}>Try again</Button></Gate>;
  return <SignIn message={message} clear={() => setMessage('')} />;
}
// eslint-disable-next-line @next/next/no-img-element
const Gate = ({ children }: { children: ReactNode }) => <main className="gate"><div className="gate-box"><img src="/logo_word.webp" alt="TIFBOX" />{children}</div></main>;

function SignIn({ message, clear }: { message: string; clear: () => void }) {
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);
  const submit = async (e: FormEvent<HTMLFormElement>) => {
    e.preventDefault();
    const f = new FormData(e.currentTarget);
    clear(); setError(''); setBusy(true);
    const { error: x } = await db.auth.signInWithPassword({ email: String(f.get('email')).trim(), password: String(f.get('password')) });
    setBusy(false);
    if (x) setError(x.code === 'invalid_credentials' ? 'The email or password is not correct.' : x.status === 429 ? 'Too many tries. Wait a minute, then try again.' : explain(x).message);
  };
  return (
    <Gate>
      <h1>Admin sign in</h1>
      <p className="muted">For TIFBOX staff only.</p>
      <form onSubmit={(e) => void submit(e)} className="form-grid">
        <label className="field"><span>Email</span><input name="email" type="email" autoComplete="username" required /></label>
        <label className="field"><span>Password</span><input name="password" type="password" autoComplete="current-password" required /></label>
        {(error || message) && <div role="alert"><Note tone="bad">{error || message}</Note></div>}
        <Button type="submit" look="primary" busy={busy}>Sign in</Button>
      </form>
    </Gate>
  );
}
