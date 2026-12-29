import { APP_STORE, CITY, EMAIL, PLANS, PLAY_STORE, SITE, rupees } from './config';

export interface PageInfo { path: string; name: string; title: string; description: string; hidden?: boolean }

/** One row per page: link name, search title and description. The sitemap is built from this list. */
export const PAGES: PageInfo[] = [
  { path: '/', name: 'Home', title: `Tiffin service in ${CITY} from home kitchens | TIFBOX`, description: `Home-cooked tiffin in ${CITY} from a kitchen you choose. Start with one trial meal, or get lunch and dinner on a weekly or monthly plan. Pay in cash or by UPI.` },
  { path: '/how-it-works', name: 'How it works', title: `How to order tiffin in ${CITY} with the TIFBOX app`, description: 'Six steps from your address to your first meal, with screens from the app. See how to choose a kitchen, a thali and a plan, pay by cash or UPI, and hold days off.' },
  { path: '/meals', name: 'Meals', title: 'Student, Office and Healthy thali tiffin | TIFBOX', description: `Three thalis for daily tiffin in ${CITY}. See who each one suits, how veg kitchens are marked, and what to check before you order lunch or dinner.` },
  { path: '/plans', name: 'Plans and prices', title: `Tiffin price in ${CITY}: weekly and monthly plans | TIFBOX`, description: `Tiffin in ${CITY} from ${rupees(PLANS[0].price)} for a trial meal and ${rupees(PLANS[3].price)} a month. Compare all five plans, meals included and the price per meal.` },
  { path: '/kitchens', name: 'Kitchens', title: `Home kitchens cooking tiffin in ${CITY} | TIFBOX`, description: `Who cooks your tiffin, how the app finds kitchens that reach your address, and how to cook with TIFBOX if you run a kitchen in ${CITY}.` },
  { path: '/delivery-info', name: 'Delivery', title: `Tiffin delivery in ${CITY}: areas and timings | TIFBOX`, description: `Where TIFBOX delivers in ${CITY}, the last time to order lunch and dinner for today, and how to follow your tiffin from the kitchen to your door.` },
  { path: '/why-tifbox', name: 'Why TIFBOX', title: `Tiffin for students, offices and families in ${CITY} | TIFBOX`, description: 'How a TIFBOX plan fits students in PGs, people at work and families, and what you can do in the app: hold days, use two addresses, reorder and get help.' },
  { path: '/faq', name: 'Help', title: 'TIFBOX help: plans, payment, delivery and refunds', description: 'Straight answers about tiffin prices, trial meals, holding days, cash and UPI payment, delivery areas, refunds and your TIFBOX account.' },
  { path: '/about', name: 'About', title: `About TIFBOX, home-cooked tiffin in ${CITY}`, description: `TIFBOX connects people in ${CITY} who need a daily meal with home cooks and small local kitchens. Read what we do and how to reach us.` },
  { path: '/contact', name: 'Contact', title: 'Contact TIFBOX by phone, WhatsApp or message', description: 'Get help with an order, a plan, a refund or meals for a group. Call, WhatsApp, email or write to the TIFBOX team.' },
  { path: '/download', name: 'Get the app', title: 'Get the TIFBOX app for Android and iPhone', description: 'Look inside the TIFBOX app and see how to get it on your phone to choose a kitchen, order tiffin and manage your plan.' },
  { path: '/privacy', name: 'Privacy Policy', title: 'Privacy Policy | TIFBOX', description: 'What information TIFBOX collects, why, who sees it and how to have your account deleted.' },
  { path: '/terms', name: 'Terms of Service', title: 'Terms of Service | TIFBOX', description: 'The terms for TIFBOX tiffin plans: orders, delivery, holding meals, validity, payment and cancellation.' },
  { path: '/refund-policy', name: 'Cancellation and Refunds', title: 'Cancellation and Refund Policy | TIFBOX', description: 'When you can cancel a TIFBOX tiffin plan, what is refunded and how the money is returned.' },
  { path: '/delete-account', name: 'Delete your account', title: 'Delete your TIFBOX account', description: 'Ask TIFBOX to delete your account and personal information, and see what is kept and why.' },
  { path: '/open', name: 'Open the app', title: 'Open TIFBOX', description: 'Open this page in the TIFBOX app.', hidden: true },
];

export const NOT_FOUND: PageInfo = { path: '/404', name: 'Not found', title: 'Page not found | TIFBOX', description: 'This page does not exist.', hidden: true };

/** Addresses of the old website, and kitchen links shared from the app. Ordering and accounts are in the app. */
export const MOVED: Record<string, string> = {
  '/app': '/download',
  '/menu': '/meals',
  '/support': '/contact',
  '/refunds': '/refund-policy',
  '/order': '/download',
  '/kitchen': '/download',
  '/login': '/download',
  '/profile': '/download',
  '/wallet': '/download',
  '/dashboard': '/download',
};

export const pageFor = (path: string) => PAGES.find((p) => p.path === path) ?? (path.startsWith('/open/') ? PAGES.find((p) => p.path === '/open')! : NOT_FOUND);

export interface Faq { q: string; a: string; group: string }

/** Every answer matches what the app and the current terms do. */
export const FAQS: Faq[] = [
  { group: 'Getting started', q: 'What is TIFBOX?', a: `TIFBOX is a tiffin service in ${CITY}. In the app you choose a home or small local kitchen that delivers to you, pick a thali and a plan, and get lunch, dinner or both brought to your door.` },
  { group: 'Getting started', q: 'Can I try one meal before I subscribe?', a: 'Yes. The Trial Plan is a single meal from the kitchen you choose. You can start a weekly or monthly plan later, with the same kitchen or another one.' },
  { group: 'Getting started', q: 'Where does TIFBOX deliver?', a: `TIFBOX delivers in ${CITY}. Each kitchen covers its own area, up to 10 km, so enter your address in the app to see which kitchens reach you.` },
  { group: 'Getting started', q: 'Is TIFBOX good for students in a PG or hostel?', a: `Yes, if a kitchen delivers to your address. The Student Thali is usually the lowest-priced choice, and you can hold meals on the days you go home. Guide prices for one meal a day start from ${rupees(PLANS[1].price)} a week or ${rupees(PLANS[3].price)} a month.` },
  { group: 'Getting started', q: 'Can I get tiffin delivered to my office?', a: 'Yes. Save your office as a delivery address. On a Two Time plan, lunch can go to the office and dinner to your home. For team meals, send us a message with the number of people and the address.' },
  { group: 'Plans and prices', q: 'How much does tiffin cost in Jaipur?', a: `On TIFBOX, guide prices for a Student Thali start from ${rupees(PLANS[0].price)} for one trial meal, ${rupees(PLANS[1].price)} for a week of one meal a day, and ${rupees(PLANS[3].price)} for a month. Lunch and dinner every day for a month starts from ${rupees(PLANS[4].price)}, about ${rupees(Math.round(PLANS[4].price / PLANS[4].meals))} a meal. Prices differ by kitchen and thali.` },
  { group: 'Plans and prices', q: 'Which plans can I choose?', a: 'There is a one-meal trial, a weekly plan and a monthly plan. Weekly and monthly plans come with one meal a day (lunch or dinner) or two meals a day (lunch and dinner).' },
  { group: 'Plans and prices', q: 'Can lunch and dinner go to different addresses?', a: 'Yes, on a Two Time plan. Give each meal its own address when you order. If your kitchen does not reach the second address, the app lets you choose another kitchen for that meal. Orders with two kitchens are paid in cash.' },
  { group: 'Plans and prices', q: 'Can I hold meals when I am away?', a: 'Yes. Open your plan in the app and choose the days to hold. Same-day lunch can usually be held until 8 AM and same-day dinner until 4 PM. Held meals are not delivered, and your plan keeps its end date. If your kitchen closes for some days, those meals move to the end and your plan gets longer.' },
  { group: 'Plans and prices', q: 'Can I change my slot in the middle of a plan?', a: 'Not in the app. Contact us and we will tell you what is possible for your plan.' },
  { group: 'Payment', q: 'How do I pay?', a: 'You pay in cash when your order arrives, or by UPI if your kitchen takes it. The app does not ask for a card or bank account. If you have TIFBOX wallet credit, you can use it when you place an order.' },
  { group: 'Payment', q: 'How does UPI payment work?', a: 'You pay the kitchen directly with your own UPI app, then send the 12-digit reference number and a screenshot in the TIFBOX app. The kitchen confirms the payment before it starts cooking. Pay before the time shown, because an unpaid UPI order is cancelled at the last time to order.' },
  { group: 'Payment', q: 'Is delivery charged separately?', a: 'No. Delivery is free on the plans in the app, and you see the total before you place an order.' },
  { group: 'Payment', q: 'Can I cancel and get a refund?', a: 'If you cancel within 24 hours of your first payment, you can get a full refund. After that, TIFBOX may offer credit for the unused part of your plan. The refund policy explains how to ask.' },
  { group: 'Delivery', q: 'When will my meal arrive?', a: 'The app shows the delivery window for your slot and the progress of each meal. Kitchens set their own serving times, so check the kitchen page before you order.' },
  { group: 'Delivery', q: 'What is the last time to order for today?', a: 'Orders for the same day normally close at 9 AM for lunch and 5 PM for dinner. Some kitchens differ. The app shows the dates and slots that are still open.' },
  { group: 'Delivery', q: 'How do I know where my order is?', a: 'Open the order in the app. It shows each step, from the kitchen accepting your meal to the delivery. Lunch and dinner are followed separately.' },
  { group: 'Meals', q: 'Can I get only vegetarian food?', a: 'Yes. Pure veg kitchens are marked in the app, and you can filter the list to show only those.' },
  { group: 'Meals', q: 'What if I have a food allergy?', a: 'Contact us before you order. Meals come from home and small kitchens that may handle nuts, dairy, gluten and other allergens.' },
  { group: 'App and account', q: 'How do I sign in?', a: 'Enter your mobile number in the app and type the 6-digit code we send you by SMS. There is no password to remember.' },
  { group: 'App and account', q: 'How do I delete my account?', a: 'In the app, open Settings and choose Delete my account. You can also use the form on the Delete your account page. We contact you first if a plan is still running.' },
];

const crumbs = (p: PageInfo) => ({
  '@type': 'BreadcrumbList',
  itemListElement: [
    { '@type': 'ListItem', position: 1, name: 'Home', item: `${SITE}/` },
    { '@type': 'ListItem', position: 2, name: p.name, item: SITE + p.path },
  ],
});

/** Structured data. It repeats only what the page itself says. */
export function schemaFor(p: PageInfo): object | null {
  if (p.hidden) return null;
  const graph: object[] = [];
  if (p.path === '/') {
    graph.push(
      { '@type': 'Organization', '@id': `${SITE}/#org`, name: 'TIFBOX', url: `${SITE}/`, logo: `${SITE}/site/icon-512.png`, email: EMAIL, telephone: '+919024345226', areaServed: { '@type': 'City', name: CITY } },
      { '@type': 'WebSite', url: `${SITE}/`, name: 'TIFBOX', publisher: { '@id': `${SITE}/#org` }, inLanguage: 'en-IN' },
    );
  } else graph.push(crumbs(p));
  if (p.path === '/faq') graph.push({ '@type': 'FAQPage', mainEntity: FAQS.map((f) => ({ '@type': 'Question', name: f.q, acceptedAnswer: { '@type': 'Answer', text: f.a } })) });
  if (p.path === '/plans') {
    graph.push({
      '@type': 'Service', name: 'TIFBOX tiffin plans', serviceType: 'Tiffin delivery', provider: { '@type': 'Organization', name: 'TIFBOX', url: `${SITE}/` }, areaServed: { '@type': 'City', name: CITY },
      hasOfferCatalog: { '@type': 'OfferCatalog', name: 'Tiffin plans', itemListElement: PLANS.map((x) => ({ '@type': 'Offer', name: x.name, description: `${x.meals} ${x.meals === 1 ? 'meal' : 'meals'}. ${x.rhythm}.`, priceSpecification: { '@type': 'PriceSpecification', minPrice: x.price, priceCurrency: 'INR' } })) },
    });
  }
  // Only once there is an app people can install.
  if ((p.path === '/download') && (PLAY_STORE || APP_STORE)) {
    graph.push({ '@type': 'MobileApplication', name: 'TIFBOX', applicationCategory: 'FoodApplication', operatingSystem: [PLAY_STORE && 'Android', APP_STORE && 'iOS'].filter(Boolean).join(', '), installUrl: PLAY_STORE || APP_STORE, offers: { '@type': 'Offer', price: '0', priceCurrency: 'INR' } });
  }
  return { '@context': 'https://schema.org', '@graph': graph };
}
