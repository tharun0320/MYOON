import { fileURLToPath } from 'node:url';
import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';

// Isolated design preview. React and Vite resolve from the workspace root's node_modules;
// nothing is installed and no Seller Portal file is imported or changed.
const workspaceRoot = fileURLToPath(new URL('../../..', import.meta.url));

export default defineConfig({
  root: fileURLToPath(new URL('.', import.meta.url)),
  base: './',
  plugins: [react()],
  server: { port: 5197, strictPort: true, fs: { allow: [workspaceRoot] } },
  build: { sourcemap: false, target: 'es2022', outDir: 'dist' },
});
