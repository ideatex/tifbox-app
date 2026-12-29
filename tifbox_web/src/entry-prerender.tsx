import { renderToString } from 'react-dom/server';
import { StaticRouter } from 'react-router-dom';
import SiteApp from './site/SiteApp';

export { FAQS, MOVED, NOT_FOUND, PAGES, schemaFor } from './site/pages';
export { ANDROID_PACKAGE, EMAIL, PHONE, PLANS, SITE } from './site/config';
export const render = (path: string) => renderToString(<StaticRouter location={path}><SiteApp /></StaticRouter>);
