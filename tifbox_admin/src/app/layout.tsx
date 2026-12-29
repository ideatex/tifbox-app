import type { Metadata, Viewport } from 'next';
import type { ReactNode } from 'react';
import '@fontsource/poppins/latin-400.css';
import '@fontsource/poppins/latin-500.css';
import '@fontsource/poppins/latin-600.css';
import '@fontsource/poppins/latin-ext-400.css';
import '@fontsource/poppins/latin-ext-500.css';
import '@fontsource/poppins/latin-ext-600.css';
import './globals.css';
import { Providers } from '@/shell/providers';

export const metadata: Metadata = { title: 'TIFBOX Admin', robots: { index: false, follow: false }, icons: { icon: '/icon-32.png', apple: '/icon-180.png' }, referrer: 'same-origin' };
export const viewport: Viewport = { width: 'device-width', initialScale: 1, themeColor: '#fbf6f1' };

export default function Layout({ children }: { children: ReactNode }) {
  return <html lang="en-IN"><body><Providers>{children}</Providers></body></html>;
}
