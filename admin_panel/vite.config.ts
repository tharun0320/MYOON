import { defineConfig, loadEnv } from 'vite';
import react from '@vitejs/plugin-react';
import { adminConfig } from './src/guard.ts';

export default defineConfig(({ command, mode, isPreview }) => {
  const env = loadEnv(mode, process.cwd(), 'VITE_MYOON_ADMIN_');
  const url = env.VITE_MYOON_ADMIN_SUPABASE_URL;
  const key = env.VITE_MYOON_ADMIN_SUPABASE_PUBLISHABLE_KEY;
  if (command === 'build' && (mode === 'local-supabase' || url || key)) {
    throw new Error('Configured Admin Panel builds are disabled in Step 04B.1. Use dev:local for the local stack.');
  }
  const config = adminConfig('http://localhost:5175', url, key);
  if ((url || key) && !config) {
    throw new Error('Admin requires a loopback Supabase URL and its local sb_publishable key.');
  }
  return {
    plugins: [react()],
    envPrefix: [],
    define: {
      __ADMIN_DEV_AUTH__: JSON.stringify(command === 'serve' && !isPreview),
      __ADMIN_SUPABASE_URL__: JSON.stringify(config?.url ?? ''),
      __ADMIN_SUPABASE_KEY__: JSON.stringify(config?.key ?? ''),
    },
    server: { host: 'localhost', port: 5175, strictPort: true },
    preview: { host: 'localhost', port: 5175, strictPort: true },
    build: { sourcemap: false, target: 'es2022' },
  };
});
