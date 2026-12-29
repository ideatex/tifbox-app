import { OFFERED } from '@/lib/status';
import type { Field, Values } from '@/ui/form';
export const ABOUT: Field[] = [
  { name: 'name', label: 'Kitchen name', required: true, maxLength: 80, half: true }, { name: 'contact_name', label: 'Contact person', required: true, maxLength: 80, half: true },
  { name: 'phone', label: 'Mobile number', type: 'tel', required: true, half: true }, { name: 'whatsapp', label: 'WhatsApp number', type: 'tel', half: true },
  { name: 'area', label: 'Area', maxLength: 80, half: true, help: 'The app shows the locality of the nearest outlet, and this when an outlet has none.' }, { name: 'cuisine', label: 'Cuisine', maxLength: 80, half: true },
  { name: 'eta', label: 'Delivery time', maxLength: 30, half: true, help: 'For example: 30–40 min. The website shows it. The app shows the delivery hours instead.' }, { name: 'starting_price', label: 'Price from', type: 'money', min: 0, whole: true, half: true },
  { name: 'description', label: 'About the kitchen', type: 'area', maxLength: 500 },
  { name: 'active_slots', label: 'Meals served', type: 'many', required: true, help: 'Used until delivery hours are added. After that, the hours decide.', options: OFFERED.map((v) => ({ value: v, label: v })) },
  { name: 'is_veg', label: 'Vegetarian only', type: 'check', half: true }, { name: 'is_verified', label: 'Verified by TIFBOX', type: 'check', half: true, help: 'Shows a badge in the app.' },
  { name: 'banner_url', label: 'Banner picture', type: 'image', folder: 'vendors' },
];
export const PRIVATE: Field[] = [{ name: 'gst_no', label: 'GST number', maxLength: 20, half: true }, { name: 'negotiated_price', label: 'Agreed price per meal', type: 'money', min: 0, half: true }];
export const inIndia = (min: number, max: number) => (v: unknown) => (Number(v) < min || Number(v) > max ? 'This is not in India. Check the number.' : null);
export const PINCODE: Field = { name: 'pincode', label: 'Pincode', required: true, half: true, check: (v) => (/^[1-9]\d{5}$/.test(String(v)) ? null : 'Enter a 6-digit pincode.') };
export const PLACE: Field[] = [
  { name: 'name', label: 'Outlet name', required: true, maxLength: 80, half: true }, { name: 'locality', label: 'Locality', maxLength: 80, half: true },
  { name: 'address_line1', label: 'Address', required: true, maxLength: 200 },
  { name: 'city', label: 'City', required: true, maxLength: 60, half: true }, PINCODE,
  { name: 'geo_lat', label: 'Latitude', type: 'number', required: true, half: true, check: inIndia(6, 38), help: 'In Google Maps, press and hold the place to see both numbers.' }, { name: 'geo_lng', label: 'Longitude', type: 'number', required: true, half: true, check: inIndia(68, 98) },
  { name: 'serviceable_radius', label: 'Delivers up to (metres)', type: 'number', required: true, whole: true, min: 500, max: 10000, half: true, help: 'Customers further away do not see this kitchen. The app never looks further than 10,000 metres.' },
];
export const NEW_KITCHEN: Values = { active_slots: OFFERED, is_veg: true };
export const NEW_PLACE: Values = { name: 'Main Outlet', city: 'Jaipur', serviceable_radius: 5000 };
export const slug = (name: string) => name.toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');
