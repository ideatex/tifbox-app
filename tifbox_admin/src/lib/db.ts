import { createClient } from '@supabase/supabase-js';

const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
const key = process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY;
export const configured = Boolean(url && key);

export const db = createClient(url || 'http://127.0.0.1:1', key || 'missing', {
  auth: { storageKey: 'tifbox-admin', persistSession: true, autoRefreshToken: true, detectSessionInUrl: false },
});

/** An error whose message is written for the person using the panel. */
export class AppError extends Error {
  constructor(message: string, readonly kind: 'update' | 'denied' | 'session' | 'offline' | 'other' = 'other') { super(message); }
}
export interface DbError { code?: string; message?: string; details?: string | null; hint?: string | null }

const MISSING = new Set(['PGRST202', 'PGRST204', 'PGRST205', '42883', '42P01', '42703']);
const DUPLICATE: [RegExp, string][] = [
  [/phone/i, 'This phone number is already used by another account.'],
  [/email/i, 'This email address is already used by another account.'],
  [/code/i, 'This code already exists.'],
  [/name/i, 'This name is already in use.'],
];

/** Short codes from the database checks, in words. */
const CODES: Record<string, string> = {
  BAD_NAME: 'Enter the full name, using letters only.', BAD_EMAIL: 'Enter a valid email address.', BAD_PHONE: 'Enter a 10-digit mobile number.',
  PHONE_IN_USE: 'This phone number is already used by another account.', PHONE_LOCKED: 'This number is used to sign in. Change it with “Set sign-in number”.',
  BAD_ADDRESS: 'Enter the flat, building and street.', BAD_PINCODE: 'Enter a 6-digit pincode.', BAD_PLACE: 'This place is not in India.',
  PAYMENT_ANSWERED: 'This payment was already answered.', REASON_NEEDED: 'Give a reason. The customer reads it.', BAD_UPI: 'Enter a valid UPI ID, such as name@bank.', BAD_UPI_NAME: 'Enter the name on the account.', NOT_PAID_YET: 'This order is not paid yet. Check the UPI payment first.',
  PHONE_NEEDED: 'This customer has not confirmed a mobile number yet.', TOO_MANY_ORDERS: 'This customer placed 10 orders in one day. That is the limit.', ADDRESS_IN_PLAN: 'A running plan is delivered to this address, and its kitchen does not deliver to the new place.',
  KITCHEN_ON_HOLD: 'The kitchen is not cooking on that day. Choose another day.', NOT_A_DELIVERY_DAY: 'The kitchen does not deliver on that weekday. Choose another day.', SLOT_CLOSED: 'The time to order this meal for that day has passed. Choose a later day.', NAME_NEEDED: 'This customer has no name yet. Add it first.',
};

export function explain(e: unknown): AppError {
  if (e instanceof AppError) return e;
  const { code = '', message = '', details } = (e ?? {}) as DbError;
  if (/failed to fetch|networkerror|load failed/i.test(message)) return new AppError('No connection to the server. Check your internet and try again.', 'offline');
  if (MISSING.has(code)) return new AppError('The TIFBOX database is not set up completely. Install the setup file from the README.', 'update');
  if (code === 'PGRST301' || code === 'PGRST303' || /jwt expired/i.test(message)) return new AppError('Your session has ended. Please sign in again.', 'session');
  if (code === '42501' || /NOT_ALLOWED|access denied|only admin/i.test(message)) return new AppError('Your account is not allowed to do this.', 'denied');
  if (code === '23505') return new AppError(DUPLICATE.find(([r]) => r.test(`${details} ${message}`))?.[1] ?? 'This already exists.');
  if (code === '23503') return new AppError('Other records still use this, so it cannot be removed or changed.');
  if (code === '23514' || code === '22P02' || code === '23502' || code === '22003') return new AppError('One of the values is not accepted. Check the form and try again.');
  if (code === 'P0001' && message) return new AppError(CODES[message] ?? message);
  return new AppError(message && message.length < 160 ? message : 'Something went wrong. Please try again.');
}

type Reply<T> = PromiseLike<{ data: T | null; error: DbError | null; count?: number | null }>;

/** Runs a query and returns its data, or throws an AppError. */
export async function get<T>(query: Reply<unknown>): Promise<T> {
  const { data, error } = await query;
  if (error) throw explain(error);
  return data as T;
}
export async function count(query: Reply<unknown>): Promise<number> {
  const { error, count: n } = await query;
  if (error) throw explain(error);
  return n ?? 0;
}
export const rpc = <T = unknown>(name: string, args: Record<string, unknown> = {}) => get<T>(db.rpc(name, args));

/** Row level security hides rows instead of failing, so a write that touched nothing is an error here. */
export async function write<T = Record<string, unknown>>(query: { select: (columns: string) => Reply<unknown> }, columns = 'id'): Promise<T[]> {
  const rows = await get<T[]>(query.select(columns));
  if (!rows?.length) throw new AppError('Nothing was saved. The record may have been removed, or your account may not change it.', 'denied');
  return rows;
}

/** Reads every row, a thousand at a time. `cut` is true when the limit was reached. */
export async function readAll<T>(page: (from: number, to: number) => Reply<unknown>, limit = 50_000): Promise<{ rows: T[]; cut: boolean }> {
  const rows: T[] = [];
  for (let from = 0; from < limit; from += 1000) {
    const part = await get<T[]>(page(from, from + 999));
    rows.push(...part);
    if (part.length < 1000) return { rows, cut: false };
  }
  return { rows, cut: true };
}

let adminId: string | null = null;
export const setAdminId = (id: string | null) => { adminId = id; };
export const currentAdminId = () => adminId;

/** Records who changed what. The change itself is already saved, so a failure is reported and not hidden. */
export async function audit(action: string, entity: string, entityId: string | null, details: Record<string, unknown> = {}) {
  const { error } = await db.from('audit_logs').insert({ action, entity_type: entity, entity_id: entityId, admin_id: adminId, details });
  if (error) window.dispatchEvent(new CustomEvent('audit-failed'));
}

/** Characters that have a meaning in the filter language are removed from what people type. */
export const clean = (text: string) => text.replace(/[,()"'\\%*:]/g, ' ').replace(/\s+/g, ' ').trim();

/** Numbers are stored without spaces, but the panel shows them with one, and people paste them with +91. */
export const phoneText = (text: string) => { const d = text.replace(/[\s+-]/g, ''); return /^\d{4,}$/.test(d) ? d.replace(/^(91|0)(?=\d{10}$)/, '') : text; };
/** Filter text for a person whose name, phone or email matches. */
export const personSearch = (text: string) => { const t = clean(text); return `full_name.ilike.%${t}%,phone.ilike.%${clean(phoneText(t))}%,email.ilike.%${t}%`; };

/** People whose name, phone or email matches, for searching records that belong to them. */
export async function findPeople(text: string, roles?: string[]): Promise<string[]> {
  let q = db.from('profiles').select('id').or(personSearch(text)).limit(150);
  if (roles) q = q.in('role', roles);
  return (await get<{ id: string }[]>(q)).map((r) => r.id);
}

/** "#12AB34CD" or part of it, as a range of ids. */
export function idRange(text: string): [string, string] | null {
  const hex = text.replace('#', '').trim().toLowerCase();
  if (!/^[0-9a-f]{4,8}$/.test(hex)) return null;
  return [`${hex.padEnd(8, '0')}-0000-0000-0000-000000000000`, `${hex.padEnd(8, 'f')}-ffff-ffff-ffff-ffffffffffff`];
}
