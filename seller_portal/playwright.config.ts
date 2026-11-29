import { defineConfig, devices } from '@playwright/test';

// Browser checks run against an explicit fixture-preview build (`vite build --mode fixtures`,
// written to dist-fixtures/ so it can never be mistaken for the release build in dist/),
// served by `vite preview`, with no Supabase variables set.
//
// The owner's Windows machine enforces Smart App Control, which blocks
// Playwright's downloaded (unsigned) Chromium build. By default the suite
// therefore drives the installed, signed Microsoft Edge (Chromium engine).
// Set PW_CHANNEL=chromium to use Playwright's bundled browser instead (e.g. CI).
const channel = process.env.PW_CHANNEL === 'chromium' ? undefined : (process.env.PW_CHANNEL ?? 'msedge');
const browser = { ...devices['Desktop Chrome'], ...(channel !== undefined ? { channel } : {}) };

export default defineConfig({
  testDir: './e2e',
  fullyParallel: true,
  workers: 3,
  retries: 0,
  reporter: [['list']],
  use: { baseURL: 'http://localhost:4174', trace: 'off' },
  webServer: {
    command: 'npx vite build --mode fixtures && npx vite preview --mode fixtures --port 4174 --strictPort',
    url: 'http://localhost:4174',
    reuseExistingServer: false,
    timeout: 120_000,
  },
  projects: [
    { name: 'mobile-360', use: { ...browser, viewport: { width: 360, height: 780 }, hasTouch: true, isMobile: false } },
    { name: 'tablet-768', use: { ...browser, viewport: { width: 768, height: 1024 } } },
    { name: 'desktop-1280', use: { ...browser, viewport: { width: 1280, height: 860 } } },
  ],
});
