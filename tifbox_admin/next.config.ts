import type { NextConfig } from 'next';

/**
 * The panel is exported as static files. There is no Next.js server and there are no API routes:
 * the browser talks to Supabase with the signed-in admin's own rights, and row level security decides.
 */
const config: NextConfig = {
  output: 'export',
  trailingSlash: true,
  images: { unoptimized: true },
  distDir: process.env.DIST_DIR || '.next',
  reactStrictMode: true,
  devIndicators: false,
  turbopack: { root: __dirname },
};
export default config;
