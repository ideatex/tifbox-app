/**
 * The database holds several spellings of each status, from different versions of the site.
 * Everything in the panel goes through these groups.
 */
export type Tone = 'neutral' | 'info' | 'warn' | 'good' | 'bad' | 'brand';
export interface Group { key: string; label: string; tone: Tone; values: string[] }

export const MEAL: Group[] = [
  { key: 'new', label: 'Not started', tone: 'warn', values: ['scheduled'] },
  { key: 'accepted', label: 'Accepted', tone: 'info', values: ['ACCEPTED'] },
  { key: 'cooking', label: 'Cooking', tone: 'info', values: ['preparing', 'PREPARING'] },
  { key: 'packed', label: 'Packed', tone: 'info', values: ['prepared', 'ready_to_deliver', 'READY_FOR_DISPATCH'] },
  { key: 'way', label: 'On the way', tone: 'brand', values: ['picked_up', 'out_for_delivery', 'OUT_FOR_DELIVERY'] },
  { key: 'done', label: 'Delivered', tone: 'good', values: ['delivered', 'DELIVERED', 'returned', 'RETURNED', 'box_collected', 'box_returned', 'completed', 'COMPLETED'] },
  { key: 'held', label: 'On hold', tone: 'neutral', values: ['held'] },
  { key: 'ended', label: 'Cancelled', tone: 'bad', values: ['cancelled', 'CANCELLED', 'REFUNDED', 'REJECTED'] },
];
export const ORDER: Group[] = [
  { key: 'new', label: 'New', tone: 'warn', values: ['pending', 'PENDING', 'placed', 'New Order'] },
  { key: 'accepted', label: 'Accepted', tone: 'info', values: ['accepted', 'Accepted', 'ACCEPTED', 'Assigned', 'Vendor Assigned'] },
  { key: 'cooking', label: 'Cooking', tone: 'info', values: ['preparing', 'Preparing', 'PREPARING'] },
  { key: 'packed', label: 'Packed', tone: 'info', values: ['ready_for_pickup', 'ready_to_deliver', 'Order Ready', 'Ready for Delivery', 'READY_FOR_DISPATCH'] },
  { key: 'way', label: 'On the way', tone: 'brand', values: ['Handed Over', 'Order Picked Up', 'Picked Up', 'OUT_FOR_DELIVERY'] },
  { key: 'done', label: 'Completed', tone: 'good', values: ['completed', 'COMPLETED', 'Delivered', 'DELIVERED', 'RETURNED', 'Tiffin Returned'] },
  { key: 'ended', label: 'Cancelled', tone: 'bad', values: ['cancelled', 'refunded', 'REJECTED'] },
];
export const PAYMENT: Record<string, { label: string; tone: Tone }> = {
  PENDING: { label: 'Not paid', tone: 'warn' }, PARTIAL: { label: 'Part paid', tone: 'warn' }, PAID: { label: 'Paid', tone: 'good' },
  PAY_LATER: { label: 'Pay later', tone: 'info' }, CANCELLED: { label: 'Cancelled', tone: 'neutral' },
};
const index = (groups: Group[]) => new Map(groups.flatMap((g) => g.values.map((v) => [v, g] as const)));
const meals = index(MEAL), orders = index(ORDER);
const unknown = (v: string | null): Group => ({ key: 'other', label: v ?? 'Not set', tone: 'neutral', values: [] });
export const mealGroup = (v: string | null) => meals.get(v ?? '') ?? unknown(v);
export const orderGroup = (v: string | null) => orders.get(v ?? '') ?? unknown(v);

/** The steps an admin can move a meal to, in order. */
export const MEAL_STEPS = [
  { value: 'ACCEPTED', label: 'Accepted', from: ['new'] },
  { value: 'PREPARING', label: 'Cooking', from: ['new', 'accepted'] },
  { value: 'READY_FOR_DISPATCH', label: 'Packed', from: ['new', 'accepted', 'cooking'] },
  { value: 'OUT_FOR_DELIVERY', label: 'On the way', from: ['new', 'accepted', 'cooking', 'packed'] },
  { value: 'DELIVERED', label: 'Delivered', from: ['new', 'accepted', 'cooking', 'packed', 'way'] },
  { value: 'RETURNED', label: 'Box returned', from: ['done'] },
];
/** The app shows a last step after delivery, when the empty box is back. */
export const boxBack = (status: string | null) => ['returned', 'box_collected', 'box_returned', 'completed'].includes((status ?? '').toLowerCase());
export const nextSteps = (status: string | null) => boxBack(status) ? [] : MEAL_STEPS.filter((s) => s.from.includes(mealGroup(status).key));
export const canCancelMeal = (status: string | null) => ['new', 'accepted', 'cooking', 'packed', 'way'].includes(mealGroup(status).key);

const SLOT: Record<string, string> = { morning: 'Lunch', lunch: 'Lunch', breakfast: 'Breakfast', evening: 'Dinner', dinner: 'Dinner' };
export const slotName = (v: string | null | undefined) => (v ?? '').toLowerCase() === 'both' ? 'Lunch and dinner' : SLOT[(v ?? '').toLowerCase()] ?? (v || '–');
/** Kitchens offer these two. Breakfast stays readable below for old records only. */
export const OFFERED = ['Lunch', 'Dinner'];
export const offered = (names: string[] | null | undefined) => OFFERED.filter((s) => (names ?? OFFERED).some((n) => slotName(n) === s));
export const SLOT_OPTIONS = [{ value: 'morning', label: 'Lunch' }, { value: 'evening', label: 'Dinner' }];
export const SLOT_VALUES: Record<string, string[]> = { Breakfast: ['breakfast'], Lunch: ['morning', 'lunch'], Dinner: ['evening', 'dinner'] };
export const MEAL_TYPES = [{ value: 'STUDENT', label: 'Student' }, { value: 'OFFICE', label: 'Office' }, { value: 'HEALTHY', label: 'Healthy' }];
/** Older rows say "STUDENT THALI". The app and the database read the start of the text, so the panel does too. */
export const mealType = (v: string | null | undefined) => MEAL_TYPES.find((m) => v?.toUpperCase().startsWith(m.value))?.value ?? null;
export const mealTypeName = (v: string | null | undefined) => MEAL_TYPES.find((m) => m.value === mealType(v))?.label ?? '–';
