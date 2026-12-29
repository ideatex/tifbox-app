import { useEffect, useState, type ReactNode } from 'react';
import { Link, NavLink, useLocation } from 'react-router-dom';
import QRCode from 'qrcode';
import { ArrowRight, Menu, MessageCircle, Play, Plus, Smartphone, X } from 'lucide-react';
import { APP_STORE, CITY, EMAIL, NOTIFY, PHONE, PHONE_LINK, PLANS, PLAY_STORE, PUBLISHED, SITE, WHATSAPP, rupees } from './config';
import type { Faq } from './pages';

const NAV = [['/how-it-works', 'How it works'], ['/meals', 'Meals'], ['/plans', 'Plans'], ['/kitchens', 'Kitchens'], ['/delivery-info', 'Delivery'], ['/faq', 'Help']] as const;

export function Header() {
  const [open, setOpen] = useState(false);
  const { pathname } = useLocation();
  useEffect(() => setOpen(false), [pathname]);
  useEffect(() => {
    if (!open) return;
    const close = (e: KeyboardEvent) => { if (e.key === 'Escape') setOpen(false); };
    window.addEventListener('keydown', close);
    return () => window.removeEventListener('keydown', close);
  }, [open]);
  return (
    <header className="top">
      <div className="wrap bar">
        <Link to="/" className="brand" aria-label="TIFBOX home"><Logo /></Link>
        <nav id="menu" className={open ? 'menu open' : 'menu'} aria-label="Main">
          {NAV.map(([to, label]) => <NavLink key={to} to={to}>{label}</NavLink>)}
        </nav>
        <Link to="/download" className="btn small">Get the app</Link>
        <button type="button" className="burger" aria-expanded={open} aria-controls="menu" aria-label={open ? 'Close menu' : 'Open menu'} onClick={() => setOpen(!open)}>
          {open ? <X /> : <Menu />}
        </button>
      </div>
    </header>
  );
}

const Logo = () => (
  <>
    <img src="/site/logo_mark.webp" alt="" className="mark" width={34} height={40} />
    <img src="/site/logo_word.webp" alt="" className="word" width={110} height={24} />
  </>
);

export function Footer() {
  const cols: [string, [string, string][]][] = [
    ['Your tiffin', [['/how-it-works', 'How it works'], ['/meals', 'Meals'], ['/plans', 'Plans and prices'], ['/kitchens', 'Kitchens'], ['/delivery-info', 'Delivery']]],
    ['TIFBOX', [['/why-tifbox', 'Why TIFBOX'], ['/about', 'About'], ['/download', 'Get the app'], ['/faq', 'Help'], ['/contact', 'Contact']]],
    ['Policies', [['/terms', 'Terms of Service'], ['/privacy', 'Privacy Policy'], ['/refund-policy', 'Cancellation and refunds'], ['/delete-account', 'Delete your account']]],
  ];
  return (
    <footer className="foot">
      <div className="wrap footgrid">
        <div>
          <span className="brand"><Logo /></span>
          <p>Home-cooked tiffin from kitchens in {CITY}.</p>
          <p className="contactlines">
            <a href={PHONE_LINK}>{PHONE}</a>
            <a href={WHATSAPP}>WhatsApp</a>
            <a href={`mailto:${EMAIL}`}>{EMAIL}</a>
          </p>
        </div>
        {cols.map(([title, links]) => (
          <nav key={title} aria-label={title}>
            <h2>{title}</h2>
            <ul>{links.map(([to, label]) => <li key={to}><Link to={to}>{label}</Link></li>)}</ul>
          </nav>
        ))}
      </div>
      <div className="wrap legal"><span>© {new Date().getFullYear()} TIFBOX, {CITY}</span></div>
    </footer>
  );
}

/** A bar at the bottom of phones, once the first screen has been scrolled past. */
export function AppBar() {
  const { pathname } = useLocation();
  const [past, setPast] = useState(false);
  useEffect(() => {
    const on = () => setPast(window.scrollY > 640);
    on();
    window.addEventListener('scroll', on, { passive: true });
    return () => window.removeEventListener('scroll', on);
  }, []);
  if (/^\/(download|open|contact|delete-account|privacy|terms|refund-policy)/.test(pathname)) return null;
  return (
    <aside className={past ? 'appbar show' : 'appbar'} aria-label="TIFBOX app">
      <img src="/site/icon-180.png" alt="" width={44} height={44} loading="lazy" />
      <p><strong>TIFBOX app</strong>{PUBLISHED ? 'Order and manage your tiffin' : 'Coming to app stores'}</p>
      <Link className="btn small" to="/download">Get the app</Link>
    </aside>
  );
}

const STORES = [['Google Play', PLAY_STORE, Play], ['App Store', APP_STORE, Smartphone]] as const;

/** Store buttons link only to a real store page. Until there is one, they say "Coming soon" and are not links. */
export function Stores() {
  return (
    <div className="stores">
      {!PUBLISHED && <a className="btn" href={NOTIFY}><MessageCircle aria-hidden /> Tell me when it’s ready</a>}
      <ul>
        {STORES.map(([name, url, Icon]) => (
          <li key={name}>
            {url ? <a className="store" href={url}><Icon aria-hidden /><span><small>Get it on</small>{name}</span></a>
              : <span className="store soon"><Icon aria-hidden /><span><small>Coming soon</small>{name}</span></span>}
          </li>
        ))}
      </ul>
    </div>
  );
}

/** Drawn as SVG, so it is part of the page and stays sharp in print. */
export function Qr({ path = '/download' }: { path?: string }) {
  const m = QRCode.create(SITE + path, { errorCorrectionLevel: 'M' }).modules;
  let d = '';
  for (let y = 0; y < m.size; y++) for (let x = 0; x < m.size; x++) if (m.get(y, x)) d += `M${x} ${y}h1v1h-1z`;
  return (
    <figure className="qr">
      <svg viewBox={`-2 -2 ${m.size + 4} ${m.size + 4}`} role="img" aria-label={`QR code for ${SITE.replace('https://', '')}${path}`} shapeRendering="crispEdges"><path fill="#fff" d={`M-2-2h${m.size + 4}v${m.size + 4}h-${m.size + 4}z`} /><path fill="#171a2b" d={d} /></svg>
      <figcaption>{PUBLISHED ? 'Scan with your phone camera to get the app' : 'Scan to open the download page on your phone'}</figcaption>
    </figure>
  );
}

export function Phone({ screen, alt, eager = false }: { screen: string; alt: string; eager?: boolean }) {
  return (
    <div className="phone">
      <img src={`/site/app-${screen}-585.webp`} srcSet={`/site/app-${screen}-390.webp 390w, /site/app-${screen}-585.webp 585w`} sizes="(max-width:760px) 62vw, 300px" alt={alt} width={585} height={1266} loading={eager ? 'eager' : 'lazy'} decoding="async" />
    </div>
  );
}

/** Food photos, saved in two sizes. */
const SIZES: Record<string, [number, number, number, number]> = {
  student: [700, 1400, 1400, 788], office: [700, 1400, 1400, 1050], healthy: [700, 1400, 1400, 934], paneer: [700, 1400, 1400, 1145], leaf: [700, 1400, 1400, 1400],
  curries: [800, 1800, 1800, 1064], kitchen: [800, 1800, 1800, 1145], pulao: [800, 1800, 1800, 1200],
};
export function Photo({ name, alt, sizes = '(max-width:760px) 100vw, 50vw', eager = false }: { name: string; alt: string; sizes?: string; eager?: boolean }) {
  const [s, l, w, h] = SIZES[name];
  return <img className="photo" src={`/site/${name}-${s}.webp`} srcSet={`/site/${name}-${s}.webp ${s}w, /site/${name}-${l}.webp ${l}w`} sizes={sizes} width={w} height={h} alt={alt} loading={eager ? 'eager' : 'lazy'} decoding="async" />;
}

/** The app's own opening: a food photo with a cream sheet rising over it. */
export function Cover({ title, photo, children }: { title: string; photo: string; children: ReactNode }) {
  return (
    <section className="cover">
      <Photo name={photo} alt="" sizes="100vw" eager />
      <div className="wrap"><h1>{title}</h1><div className="lead">{children}</div></div>
    </section>
  );
}

export function Intro({ title, children }: { title: string; children: ReactNode }) {
  return <section className="wrap intro"><h1>{title}</h1><div className="lead">{children}</div></section>;
}

export function Faqs({ items }: { items: Faq[] }) {
  return (
    <div className="faqs">
      {items.map((f) => (
        <details key={f.q}><summary><h3>{f.q}</h3><Plus aria-hidden /></summary><p>{f.a}</p></details>
      ))}
    </div>
  );
}

/** Ends an inside page: one place to read on, one way to the app. */
export function Next({ to, label, text }: { to: string; label: string; text: string }) {
  return (
    <section className="wrap next">
      <Link className="onward" to={to}><small>{text}</small><strong>{label}</strong><ArrowRight aria-hidden /></Link>
      <Link className="toapp" to="/download"><img src="/site/icon-180.png" alt="" width={56} height={56} loading="lazy" /><span><strong>Get the TIFBOX app</strong>Choosing, ordering and tracking all happen there.</span><ArrowRight aria-hidden /></Link>
    </section>
  );
}

export const SampleNote = () => <p className="fine">App screens show sample kitchens, people and prices.</p>;

const LENGTHS = [['One meal', 1], ['A week', 7], ['A month', 30]] as const;

/** Every dot is one meal. Prices come from the same list as the table on the plans page. */
export function PlanPicker() {
  const [days, setDays] = useState(30);
  const [both, setBoth] = useState(true);
  const two = both && days > 1;
  const plan = PLANS.find((p) => p.meals === days * (two ? 2 : 1))!;
  return (
    <div className="picker">
      <div className="choices">
        <fieldset>
          <legend>How long?</legend>
          <div className="seg">{LENGTHS.map(([label, n]) => <label key={n}><input type="radio" name="days" checked={days === n} onChange={() => setDays(n)} /><span>{label}</span></label>)}</div>
        </fieldset>
        <fieldset disabled={days === 1}>
          <legend>Which meals?</legend>
          <div className="seg">
            <label><input type="radio" name="both" checked={!two} onChange={() => setBoth(false)} /><span>Lunch or dinner</span></label>
            <label><input type="radio" name="both" checked={two} onChange={() => setBoth(true)} /><span>Lunch and dinner</span></label>
          </div>
        </fieldset>
        <div className="answer" aria-live="polite">
          <h3>{plan.name}</h3>
          <p className="price"><small>from</small> {rupees(plan.price)}</p>
          <p>{plan.meals === 1 ? 'One meal, lunch or dinner. No plan to commit to.' : `${plan.meals} meals over ${days} days, about ${rupees(Math.round(plan.price / plan.meals))} a meal.`}</p>
        </div>
      </div>
      <div className="days" data-days={days} aria-hidden>
        <div className="cells" key={days}>{Array.from({ length: days }, (_, i) => <span key={i} className={two ? 'day two' : 'day'} style={{ animationDelay: `${i * 12}ms` }}><i /><i /></span>)}</div>
        <p><span><i className="sun" />{two ? 'Lunch' : 'Lunch or dinner'}</span>{two && <span><i className="moon" />Dinner</span>}</p>
      </div>
    </div>
  );
}
