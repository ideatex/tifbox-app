const TZ = 'Asia/Kolkata';
const dayFmt = new Intl.DateTimeFormat('en-CA', { timeZone: TZ });
export const today = () => dayFmt.format(new Date());
export const dayOf = (at: string | Date) => dayFmt.format(new Date(at));
export const addDays = (day: string, n: number) => { const d = new Date(`${day}T00:00:00Z`); d.setUTCDate(d.getUTCDate() + n); return d.toISOString().slice(0, 10); };
export const daysBetween = (a: string, b: string) => Math.round((Date.parse(`${b}T00:00:00Z`) - Date.parse(`${a}T00:00:00Z`)) / 86_400_000);
/** The first and last moment of a day in India, for filtering timestamps. */
export const dayStart = (day: string) => `${day}T00:00:00+05:30`;
export const dayEnd = (day: string) => `${day}T23:59:59.999+05:30`;

const inr = new Intl.NumberFormat('en-IN', { maximumFractionDigits: 2 });
export const money = (n: number | string | null | undefined) => { const v = Number(n ?? 0); return `${v < 0 ? '−' : ''}₹${inr.format(Math.abs(v))}`; };
export const num = (n: number | null | undefined) => inr.format(Number(n ?? 0));

const part = (o: Intl.DateTimeFormatOptions) => new Intl.DateTimeFormat('en-IN', { timeZone: TZ, ...o });
const d1 = part({ day: 'numeric', month: 'short' }), d2 = part({ day: 'numeric', month: 'short', year: 'numeric' }), t1 = part({ hour: 'numeric', minute: '2-digit', hour12: true }), w1 = part({ weekday: 'short', day: 'numeric', month: 'short' });
const asDate = (v: string) => new Date(v.length === 10 ? `${v}T12:00:00+05:30` : v);
export const date = (v: string | null | undefined) => { if (!v) return '–'; const d = asDate(v); return (dayOf(d).slice(0, 4) === today().slice(0, 4) ? d1 : d2).format(d); };
export const weekday = (v: string) => w1.format(asDate(v));
export const time = (v: string) => t1.format(new Date(v));
export const dateTime = (v: string | null | undefined) => (v ? `${date(v)}, ${time(v)}` : '–');
/** "13:30:00" from a time column. */
export const clock = (v: string | null | undefined) => { if (!v) return '–'; const [h, m] = v.split(':').map(Number); return `${h % 12 || 12}:${String(m).padStart(2, '0')} ${h < 12 ? 'am' : 'pm'}`; };

export const ref = (id: string | null | undefined) => (id ? `#${id.slice(0, 8).toUpperCase()}` : '–');
export const phone = (v: string | null | undefined) => { if (!v) return '–'; const d = v.replace(/\D/g, '').slice(-10); return d.length === 10 ? `${d.slice(0, 5)} ${d.slice(5)}` : v; };
/** Ten digits, the way the app and website store numbers. Null when it is not an Indian mobile number. */
export const cleanPhone = (v: string) => { const d = v.replace(/\D/g, '').replace(/^(0|91)(?=\d{10}$)/, ''); return /^[6-9]\d{9}$/.test(d) ? d : null; };
export const plural = (n: number, one: string, many = `${one}s`) => `${num(n)} ${n === 1 ? one : many}`;
export const titled = (v: string) => { const s = v.replace(/_/g, ' ').toLowerCase(); return s.charAt(0).toUpperCase() + s.slice(1); };
