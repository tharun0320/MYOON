/// <reference types="vitest/config" />
import { defineConfig, loadEnv } from 'vite';
import react from '@vitejs/plugin-react';

// Only VITE_MYOON_* variables reach the browser. Never put a service-role key,
// JWT secret, payment secret or cron secret in any VITE_ variable.
//
// Fixture (synthetic data) builds exist only for previews and browser tests. They are made
// with `--mode fixtures` and written to dist-fixtures/, so dist/ only ever holds a release
// build. A release build that asks for fixtures any other way is refused rather than built.
const FIXTURE_MODE = 'fixtures';
// Step 01B: local Supabase (synthetic test OTPs, local keys) is development-only. It is never built.
const LOCAL_SUPABASE_MODE = 'local-supabase';

export default defineConfig(({ command, mode }) => {
  const env = loadEnv(mode, process.cwd(), 'VITE_MYOON_');
  const fixtureBuild = mode === FIXTURE_MODE;

  if (command === 'build' && !fixtureBuild && env.VITE_MYOON_SELLER_BACKEND === FIXTURE_MODE) {
    throw new Error(
      'Refusing to build: VITE_MYOON_SELLER_BACKEND=fixtures would put synthetic sign-in into a ' +
        'release build. Use `npm run build:fixtures` (output: dist-fixtures/) for a fixture preview.',
    );
  }

  // loadEnv types every key as string, but a missing key is undefined at runtime.
  const localUrl = env.VITE_MYOON_SUPABASE_URL as string | undefined;
  const localKey = env.VITE_MYOON_SUPABASE_PUBLISHABLE_KEY as string | undefined;
  const asksForLocal = mode === LOCAL_SUPABASE_MODE || env.VITE_MYOON_SELLER_BACKEND === LOCAL_SUPABASE_MODE;
  if (command === 'build' && (asksForLocal || (localUrl ?? '') !== '' || (localKey ?? '') !== '')) {
    throw new Error(
      'Refusing to build: local Supabase settings (mode local-supabase, VITE_MYOON_SUPABASE_URL or ' +
        'VITE_MYOON_SUPABASE_PUBLISHABLE_KEY) must never reach a build. They are for `npm run dev:local` only.',
    );
  }
  if (asksForLocal && !/^http:\/\/(127\.0\.0\.1|localhost):\d+\/?$/.test(localUrl ?? '')) {
    throw new Error('Local Supabase mode needs VITE_MYOON_SUPABASE_URL=http://127.0.0.1:54321 (local endpoints only).');
  }

  return {
    plugins: [react()],
    envPrefix: 'VITE_MYOON_',
    server: { port: 5174, strictPort: true },
    preview: { port: 4174, strictPort: true },
    build: {
      sourcemap: false,
      target: 'es2022',
      outDir: fixtureBuild ? 'dist-fixtures' : 'dist',
    },
    test: {
      environment: 'jsdom',
      globals: true,
      setupFiles: ['./src/test/setup.ts'],
      include: ['src/**/*.test.{ts,tsx}'],
      css: false,
      // Each worker runs its own jsdom. Half the cores leaves headroom for the rest of the
      // machine (dev servers, browsers) so CPU-heavy journeys keep a stable runtime; measured
      // wall time is the same as with the default (cores - 1).
      maxWorkers: '50%',
    },
  };
});
