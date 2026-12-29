import { useEffect, useRef, useState, type FormEvent } from 'react';
import { PHONE, PHONE_LINK } from './config';

const TOPICS = [['order', 'An order'], ['plan', 'A plan'], ['delivery', 'Delivery'], ['payment', 'Payment'], ['refund', 'A refund'], ['bulk', 'Bulk or office meals'], ['kitchen', 'Cooking with TIFBOX'], ['general', 'Something else']];

/**
 * The only thing this website sends anywhere: a message for the support list
 * in the admin panel. It can add a message and nothing else, and it uses the public key.
 */
const { VITE_SUPABASE_URL: API, VITE_SUPABASE_ANON_KEY: KEY } = import.meta.env;

export default function ContactForm({ deleting = false }: { deleting?: boolean }) {
  const [state, setState] = useState<'idle' | 'busy' | 'error' | 'many'>('idle');
  const [ref, setRef] = useState('');
  const form = useRef<HTMLFormElement>(null);

  // Links such as /contact?topic=delivery&message=... fill the form in.
  useEffect(() => {
    const q = new URLSearchParams(window.location.search);
    const fill = (k: string, value: string | null) => { const el = form.current?.elements.namedItem(k); if (value && el) (el as HTMLInputElement).value = value; };
    if (TOPICS.some(([k]) => k === q.get('topic'))) fill('topic', q.get('topic'));
    fill('message', q.get('message')?.slice(0, 500) ?? null);
  }, []);

  const send = async (e: FormEvent<HTMLFormElement>) => {
    e.preventDefault();
    const f = new FormData(e.currentTarget);
    const v = (k: string) => String(f.get(k) ?? '').trim();
    setState('busy');
    try {
      const r = await fetch(`${API}/rest/v1/rpc/submit_support_ticket`, { method: 'POST', headers: { apikey: KEY, 'content-type': 'application/json' }, body: JSON.stringify({
        p_name: v('name'), p_contact: v('contact'), p_topic: deleting ? 'delete_account' : v('topic'),
        p_message: v('message') || 'Please delete my TIFBOX account.', p_source: 'website', p_website: v('website'),
      }) });
      const data = await r.json();
      if (!r.ok) { setState(data?.message === 'TOO_MANY' ? 'many' : 'error'); return; }
      setRef(String(data));
      setState('idle');
    } catch {
      setState('error');
    }
  };

  if (ref) {
    return (
      <div className="panel done" role="status">
        <h2>{deleting ? 'Request sent' : 'Message sent'}</h2>
        <p>Your reference is <strong>{ref}</strong>. We will reply to the phone number or email you gave.</p>
      </div>
    );
  }
  return (
    <form ref={form} className="panel form" onSubmit={send}>
      <label>Your name<input name="name" required minLength={2} maxLength={80} autoComplete="name" /></label>
      <label>Mobile number or email{deleting && ' on your account'}<input name="contact" required minLength={5} maxLength={120} autoComplete="tel" /></label>
      {!deleting && <label>What is it about?<select name="topic" defaultValue="order">{TOPICS.map(([k, l]) => <option key={k} value={k}>{l}</option>)}</select></label>}
      <label>{deleting ? 'Anything we should know? (optional)' : 'Your message'}<textarea name="message" rows={5} required={!deleting} minLength={10} maxLength={2000} /></label>
      <label className="trap" aria-hidden="true">Website<input name="website" tabIndex={-1} autoComplete="off" /></label>
      {(state === 'error' || state === 'many') && (
        <p className="err" role="alert">
          {state === 'many' ? 'You have sent several messages already. Please wait an hour' : 'Your message was not sent. Please try again'}, or call <a href={PHONE_LINK}>{PHONE}</a>.
        </p>
      )}
      <button className="btn" disabled={state === 'busy'}>{state === 'busy' ? 'Sending…' : deleting ? 'Ask us to delete my account' : 'Send message'}</button>
    </form>
  );
}
