import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';

export default defineConfig({
  plugins: [react()],
  build: { copyPublicDir: !process.argv.includes('--ssr') },
  // The prerender step runs in Node; bundle what Node cannot load itself.
  ssr: { noExternal: true },
});
