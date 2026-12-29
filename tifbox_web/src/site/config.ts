/** Facts and links the public website uses. Change them here only. */
const env = import.meta.env;
const link = (v: unknown) => (typeof v === 'string' && v.startsWith('https://') ? v : '');

export const SITE = 'https://tifbox.in';
export const CITY = 'Jaipur';
export const PHONE = '+91 90243 45226';
export const PHONE_LINK = 'tel:+919024345226';
export const WHATSAPP = 'https://wa.me/919024345226';
export const EMAIL = 'tifboxoffical.info@gmail.com';

/** Empty until the app is published. The site then says so instead of linking nowhere. */
export const PLAY_STORE = link(env.VITE_PLAY_STORE_URL);
export const APP_STORE = link(env.VITE_APP_STORE_URL);
export const PUBLISHED = Boolean(PLAY_STORE || APP_STORE);
/** Opens a ready-written WhatsApp message. Used until the app is in the stores. */
export const NOTIFY = `${WHATSAPP}?text=${encodeURIComponent('Hi TIFBOX, please tell me when the app is ready.')}`;
export const ANDROID_PACKAGE = 'com.tifboxmeals.tifbox';

/**
 * Price guide for a Student Thali, copied by hand from the price list in the admin panel.
 * A kitchen can set its own price, so pages always say the app has the final one.
 */
export const PLANS = [
  { name: 'Trial Plan', price: 80, meals: 1, rhythm: 'Lunch or dinner, once', note: 'Taste a kitchen before you commit to it.' },
  { name: 'Weekly One Time', price: 599, meals: 7, rhythm: 'Lunch or dinner, every day', note: 'A full week, once a day.' },
  { name: 'Weekly Two Time', price: 1099, meals: 14, rhythm: 'Lunch and dinner, every day', note: 'Both meals for a week.' },
  { name: 'Monthly One Time', price: 2199, meals: 30, rhythm: 'Lunch or dinner, every day', note: 'One meal a day for the month.' },
  { name: 'Monthly Two Time', price: 3999, meals: 60, rhythm: 'Lunch and dinner, every day', note: 'The lowest price per meal.' },
] as const;

export const rupees = (n: number) => `₹${n.toLocaleString('en-IN')}`;
