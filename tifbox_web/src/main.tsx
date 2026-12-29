import { createRoot, hydrateRoot } from 'react-dom/client';
import { BrowserRouter } from 'react-router-dom';
import SiteApp from './site/SiteApp';
import './site/styles';

const root = document.getElementById('root');
if (!root) throw new Error('Failed to find the root element');

const app = <BrowserRouter><SiteApp /></BrowserRouter>;
// Built pages already hold their HTML; the fallback page is empty.
if (root.dataset.page === window.location.pathname) hydrateRoot(root, app);
else { root.replaceChildren(); createRoot(root).render(app); }
