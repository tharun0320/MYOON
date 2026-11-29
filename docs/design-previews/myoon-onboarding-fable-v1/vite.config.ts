import { fileURLToPath } from 'node:url';
import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';

// Standalone design preview. It resolves React, Vite, the fonts and @myoon/contracts from the
// workspace root's node_modules; nothing is installed and no workspace file is changed.
const workspaceRoot = fileURLToPath(new URL('../../..', import.meta.url));

export default defineConfig({
  root: fileURLToPath(new URL('.', import.meta.url)),
  base: './',
  plugins: [react()],
  server: { port: 5199, strictPort: true, fs: { allow: [workspaceRoot] } },
  preview: { port: 4199, strictPort: true },
  build: { sourcemap: false, target: 'es2022', outDir: 'dist' },
});
