import { useEffect, type ReactElement } from 'react';
import { Navigate, Route, Routes, useLocation } from 'react-router-dom';
import { MOVED, NOT_FOUND, PAGES, pageFor, schemaFor } from './pages';
import { SITE } from './config';
import { AppBar, Footer, Header } from './ui';
import * as V from './views';

const VIEW: Record<string, ReactElement> = {
  '/': <V.Home />, '/how-it-works': <V.HowItWorks />, '/meals': <V.Meals />, '/plans': <V.PlansPage />, '/why-tifbox': <V.Why />, '/kitchens': <V.Kitchens />,
  '/delivery-info': <V.Delivery />, '/faq': <V.FaqPage />, '/about': <V.About />, '/contact': <V.Contact />, '/download': <V.Download />, '/privacy': <V.Privacy />,
  '/terms': <V.Terms />, '/refund-policy': <V.Refunds />, '/delete-account': <V.DeleteAccount />, '/open': <V.OpenApp />,
};

/** Keeps the title and search tags right while moving between pages. */
function Head() {
  const { pathname } = useLocation();
  useEffect(() => {
    const p = pageFor(pathname);
    document.title = p.title;
    const set = (sel: string, attr: string, value: string) => document.head.querySelector(sel)?.setAttribute(attr, value);
    set('meta[name="description"]', 'content', p.description);
    set('meta[name="robots"]', 'content', p.hidden ? 'noindex' : 'index, follow');
    set('link[rel="canonical"]', 'href', SITE + (p === NOT_FOUND ? '/' : p.path));
    set('meta[property="og:title"]', 'content', p.title);
    set('meta[property="og:description"]', 'content', p.description);
    set('meta[property="og:url"]', 'content', SITE + p.path);
    const ld = document.getElementById('ld');
    if (ld) ld.textContent = JSON.stringify(schemaFor(p) ?? {});
    if (!window.location.hash) window.scrollTo(0, 0);
  }, [pathname]);
  return null;
}

const Moved = ({ to }: { to: string }) => <Navigate to={{ pathname: to, search: useLocation().search }} replace />;

export default function SiteApp() {
  return (
    <div className="site">
      <a className="skip" href="#content">Skip to content</a>
      <Head />
      <Header />
      <main id="content">
        <Routes>
          {PAGES.map((p) => <Route key={p.path} path={p.path === '/open' ? '/open/*' : p.path} element={VIEW[p.path]} />)}
          {Object.entries(MOVED).map(([from, to]) => <Route key={from} path={`${from}/*`} element={<Moved to={to} />} />)}
          <Route path="*" element={<V.NotFound />} />
        </Routes>
      </main>
      <Footer />
      <AppBar />
    </div>
  );
}
