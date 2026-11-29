import { defineConfig, devices } from '@playwright/test';

// Step 01B: real browser checks against the LOCAL Supabase stack (`npm run local:start` first).
// Serves `vite --mode local-supabase` (dev server only; that mode can never be built). One worker:
// the tests share six synthetic numbers and the server's 60 s resend cooldown.
const channel = process.env.PW_CHANNEL === 'chromium' ? undefined : (process.env.PW_CHANNEL ?? 'msedge');

export default defineConfig({
  testDir: './e2e-local',
  workers: 1,
  retries: 0,
  timeout: 180_000,
  reporter: [['list']],
  use: { baseURL: 'http://localhost:5174', trace: 'off', ...devices['Desktop Chrome'], ...(channel !== undefined ? { channel } : {}), viewport: { width: 1280, height: 860 } },
  webServer: {
    command: 'node ../local-dev/seller-auth/scripts/guard.mjs && npx vite --mode local-supabase',
    url: 'http://localhost:5174/sign-in',
    reuseExistingServer: false,
    timeout: 120_000,
  },
});
