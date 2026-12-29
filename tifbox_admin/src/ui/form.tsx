'use client';
import { useQueryClient } from '@tanstack/react-query';
import { ImageUp, X } from 'lucide-react';
import { useId, useRef, useState, type ReactNode } from 'react';
import { db, explain } from '@/lib/db';
import { cleanPhone } from '@/lib/format';
import { Button, Note, cx } from './controls';
import { Dialog, useShell } from './overlay';

// eslint-disable-next-line @typescript-eslint/no-explicit-any
export type Values = Record<string, any>;
export interface Option { value: string; label: string }
export interface Field {
  name: string; label: string; help?: string; required?: boolean; half?: boolean;
  type?: 'text' | 'email' | 'tel' | 'password' | 'number' | 'money' | 'date' | 'time' | 'area' | 'select' | 'check' | 'many' | 'tags' | 'image' | 'heading';
  options?: Option[]; min?: number; max?: number; whole?: boolean; maxLength?: number; minLength?: number;
  show?: (v: Values) => boolean; check?: (value: unknown, all: Values) => string | null; folder?: string;
}

/** Returns the message for a field, or null when it is fine. */
export function problem(f: Field, v: Values): string | null {
  const x = v[f.name];
  const blank = x === undefined || x === null || x === '' || (Array.isArray(x) && !x.length);
  if (blank) return f.required && f.type !== 'check' ? (f.type === 'select' ? `Choose ${f.label.toLowerCase()}.` : `Enter ${f.label.toLowerCase()}.`) : null;
  if (f.type === 'email' && !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(x)) return 'Enter a valid email address.';
  if (f.type === 'tel' && !cleanPhone(x)) return 'Enter a 10-digit mobile number.';
  if (f.type === 'number' || f.type === 'money') {
    const n = Number(x);
    if (!Number.isFinite(n)) return 'Enter a number.';
    if (f.whole && !Number.isInteger(n)) return 'Enter a whole number.';
    if (f.min !== undefined && n < f.min) return `This must be ${f.min} or more.`;
    if (f.max !== undefined && n > f.max) return `This must be ${f.max} or less.`;
  }
  if (f.minLength && String(x).length < f.minLength) return `Use at least ${f.minLength} characters.`;
  return f.check?.(x, v) ?? null;
}
/** Numbers become numbers, blanks become null, phones become ten digits. */
export function tidy(fields: Field[], v: Values): Values {
  const out: Values = {};
  for (const f of fields) {
    if (f.type === 'heading' || (f.show && !f.show(v))) continue;
    let x = v[f.name];
    if (typeof x === 'string') x = f.type === 'password' ? x : x.trim();
    if (f.type === 'check') x = Boolean(x);
    else if (f.type === 'many' || f.type === 'tags') x = x ?? [];
    else if (x === '' || x === undefined) x = null;
    else if (f.type === 'number' || f.type === 'money') x = x === null ? null : Number(x);
    else if (f.type === 'tel') x = x === null ? null : cleanPhone(x);
    else if (f.type === 'email') x = x?.toLowerCase();
    out[f.name] = x;
  }
  return out;
}

export function Input({ field: f, value, onChange, error, id }: { field: Field; value: unknown; onChange: (v: unknown) => void; error?: string; id: string }) {
  const aria = { id, 'aria-invalid': error ? true : undefined, 'aria-describedby': cx(f.help && `${id}-h`, error && `${id}-e`) || undefined };
  const text = (value ?? '') as string;
  switch (f.type) {
    case 'area': return <textarea {...aria} rows={3} maxLength={f.maxLength} value={text} onChange={(e) => onChange(e.target.value)} />;
    case 'select': return <select {...aria} value={text} onChange={(e) => onChange(e.target.value)}>{(!f.required || !text) && <option value="">{f.required ? 'Choose…' : 'None'}</option>}{f.options?.map((o) => <option key={o.value} value={o.value}>{o.label}</option>)}</select>;
    case 'many': {
      const list = (value as string[]) ?? [];
      return <div className="many" role="group" aria-label={f.label} id={id} tabIndex={-1}>{f.options?.length ? f.options.map((o) => <label key={o.value}><input type="checkbox" checked={list.includes(o.value)} onChange={(e) => onChange(e.target.checked ? [...list, o.value] : list.filter((x) => x !== o.value))} />{o.label}</label>) : <span className="muted">Nothing to choose from yet.</span>}</div>;
    }
    case 'tags': return <TagInput {...aria} value={(value as string[]) ?? []} onChange={onChange} />;
    case 'image': return <ImageInput id={id} value={text} onChange={onChange} folder={f.folder ?? 'admin'} />;
    case 'number': case 'money': return <input {...aria} type="text" inputMode={f.whole ? 'numeric' : 'decimal'} value={String(value ?? '')} onChange={(e) => onChange(e.target.value)} />;
    default: return <input {...aria} type={f.type ?? 'text'} maxLength={f.maxLength} autoComplete={f.type === 'password' ? 'new-password' : 'off'} value={text} onChange={(e) => onChange(e.target.value)} />;
  }
}
function TagInput({ value, onChange, ...rest }: { value: string[]; onChange: (v: string[]) => void; id: string }) {
  const [t, setT] = useState('');
  const add = () => { const items = t.split(',').map((x) => x.trim()).filter((x) => x && !value.includes(x)); if (items.length) onChange([...value, ...items]); setT(''); };
  return (
    <div className="tag-input">
      {value.map((x) => <span key={x} className="tag">{x}<button type="button" aria-label={`Remove ${x}`} onClick={() => onChange(value.filter((y) => y !== x))}><X aria-hidden /></button></span>)}
      <input {...rest} value={t} placeholder="Type and press Enter" onChange={(e) => setT(e.target.value)} onBlur={add} onKeyDown={(e) => { if (e.key === 'Enter' || e.key === ',') { e.preventDefault(); add(); } }} />
    </div>
  );
}
function ImageInput({ value, onChange, folder, id }: { value: string; onChange: (v: string) => void; folder: string; id: string }) {
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const file = useRef<HTMLInputElement>(null);
  const pick = async (f?: File) => {
    if (!f) return;
    setError('');
    const ext = ({ 'image/jpeg': 'jpg', 'image/png': 'png', 'image/webp': 'webp' } as Record<string, string>)[f.type];
    if (!ext) return setError('Choose a JPG, PNG or WebP picture.');
    if (f.size > 5 * 1024 * 1024) return setError('The picture must be smaller than 5 MB.');
    setBusy(true);
    const path = `${folder}/${crypto.randomUUID()}.${ext}`;
    const { error: e } = await db.storage.from('meal-images').upload(path, f, { contentType: f.type });
    setBusy(false);
    if (file.current) file.current.value = '';
    if (e) return setError(explain(e).message);
    onChange(db.storage.from('meal-images').getPublicUrl(path).data.publicUrl);
  };
  return (
    <div className="image-input">
      {/* eslint-disable-next-line @next/next/no-img-element */}
      {value && <img src={value} alt="Selected picture" />}
      <div>
        <input ref={file} id={id} type="file" accept="image/jpeg,image/png,image/webp" className="sr-only" onChange={(e) => void pick(e.target.files?.[0])} />
        <Button small icon={ImageUp} busy={busy} onClick={() => file.current?.click()}>{value ? 'Replace' : 'Upload picture'}</Button>
        {value && <Button small look="quiet" onClick={() => onChange('')}>Remove</Button>}
        {error && <p className="field-error" role="alert">{error}</p>}
      </div>
    </div>
  );
}

interface FormProps { fields: Field[]; initial?: Values; submit: string; onSubmit: (v: Values) => Promise<unknown>; done: string | null; after?: () => void; onCancel?: () => void; note?: ReactNode; dialog?: boolean; onBusy?: (b: boolean) => void; danger?: boolean }
export function Form({ fields, initial = {}, submit, onSubmit, done, after, onCancel, note, dialog, onBusy, danger }: FormProps) {
  const [v, setV] = useState<Values>(() => ({ ...initial }));
  const [errors, setErrors] = useState<Record<string, string>>({});
  const [failure, setFailure] = useState('');
  const [busy, setBusy] = useState(false);
  const base = useId();
  const client = useQueryClient();
  const { say } = useShell();
  const seen = fields.filter((f) => !f.show || f.show(v));
  const send = async () => {
    const bad: Record<string, string> = {};
    for (const f of seen) { const p = problem(f, v); if (p) bad[f.name] = p; }
    setErrors(bad); setFailure('');
    const first = seen.find((f) => bad[f.name]);
    if (first) return document.getElementById(`${base}${first.name}`)?.focus();
    setBusy(true); onBusy?.(true);
    try { await onSubmit(tidy(fields, v)); if (done) say(done); void client.invalidateQueries(); after?.(); }
    catch (e) { setFailure(explain(e).message); void client.invalidateQueries(); }
    finally { setBusy(false); onBusy?.(false); }
  };
  return (
    <form noValidate onSubmit={(e) => { e.preventDefault(); if (!busy) void send(); }}>
      <div className={dialog ? 'dialog-body' : undefined}>
        {note}
        <div className="form-grid">
          {seen.map((f) => {
            const id = `${base}${f.name}`;
            const set = (x: unknown) => { setV((o) => ({ ...o, [f.name]: x })); setErrors(({ [f.name]: _gone, ...rest }) => rest); };
            if (f.type === 'heading') return <h3 key={f.name} className="form-heading">{f.label}</h3>;
            if (f.type === 'check') return <label key={f.name} className={cx('field-check', f.half && 'half')}><input id={id} type="checkbox" aria-invalid={errors[f.name] ? true : undefined} checked={Boolean(v[f.name])} onChange={(e) => set(e.target.checked)} /><span>{f.label}{f.help && <small>{f.help}</small>}{errors[f.name] && <small className="field-error" role="alert">{errors[f.name]}</small>}</span></label>;
            const group = f.type === 'many';
            return (
              <div key={f.name} className={cx('field', f.half && 'half')}>
                {group ? <span>{f.label}</span> : <label htmlFor={id}>{f.label}{!f.required && <em> (optional)</em>}{f.type === 'money' && <em> ₹</em>}</label>}
                <Input field={f} id={id} value={v[f.name]} onChange={set} error={errors[f.name]} />
                {f.help && <small id={`${id}-h`}>{f.help}</small>}
                {errors[f.name] && <small id={`${id}-e`} className="field-error">{errors[f.name]}</small>}
              </div>
            );
          })}
        </div>
        {failure && <div role="alert"><Note tone="bad">{failure}</Note></div>}
      </div>
      <div className={dialog ? 'dialog-foot' : 'form-foot'}>
        {onCancel && <Button onClick={onCancel} disabled={busy}>Go back</Button>}
        <Button type="submit" look={danger ? 'danger' : 'primary'} busy={busy}>{submit}</Button>
      </div>
    </form>
  );
}
export function FormDialog({ title, onClose, wide, ...form }: Omit<FormProps, 'dialog' | 'onCancel' | 'after' | 'onBusy'> & { title: string; onClose: () => void; wide?: boolean }) {
  const [busy, setBusy] = useState(false);
  return <Dialog title={title} onClose={onClose} wide={wide} locked={busy}><Form {...form} dialog onBusy={setBusy} onCancel={onClose} after={onClose} /></Dialog>;
}
