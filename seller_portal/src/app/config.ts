import { z } from 'zod';

export const BackendModeSchema = z.enum(['fixtures', 'supabase', 'local-supabase']);
export type BackendMode = z.infer<typeof BackendModeSchema>;

export interface BackendModeEnv {
  /** Vite mode: 'development', 'production', 'test', or 'fixtures' for the explicit preview. */
  readonly mode?: string;
  /** True in any `vite build` output. */
  readonly prod?: boolean;
}

/**
 * Which backend the app talks to. Fixtures (synthetic stores, test OTP codes, personas,
 * developer controls) are opt-in only:
 *
 * - `--mode fixtures` (`npm run dev:fixtures`, `npm run build:fixtures`): fixtures. Fixture
 *   builds are written to `dist-fixtures/`, never `dist/` (see vite.config.ts).
 * - Any other production build: always the real backend. vite.config.ts also refuses to build
 *   when VITE_MYOON_SELLER_BACKEND=fixtures is set without `--mode fixtures`.
 * - Development and tests: fixtures only when VITE_MYOON_SELLER_BACKEND=fixtures.
 *
 * - Local Supabase (Step 01B): development only, `--mode local-supabase` (`npm run dev:local`)
 *   or VITE_MYOON_SELLER_BACKEND=local-supabase. Never in a production build; vite.config.ts
 *   also refuses to build in that mode.
 *
 * Anything else, including no value or an unknown value, is the real backend. Until a Supabase
 * adapter exists that backend refuses every call (`not_configured`), so the app fails closed
 * instead of falling back to synthetic authentication.
 */
export function readBackendMode(raw: string | undefined, env: BackendModeEnv = {}): BackendMode {
  if (env.mode === 'fixtures') return 'fixtures';
  if (env.prod === true) return 'supabase';
  if (env.mode === 'local-supabase' || raw === 'local-supabase') return 'local-supabase';
  return raw === 'fixtures' ? 'fixtures' : 'supabase';
}

/** Statically false in a production build, so fixture-only code is dropped from it. */
export const IS_FIXTURE_BUILD: boolean = !import.meta.env.PROD || import.meta.env.MODE === 'fixtures';

export const BACKEND_MODE: BackendMode = readBackendMode(import.meta.env.VITE_MYOON_SELLER_BACKEND, {
  prod: import.meta.env.PROD,
  mode: import.meta.env.MODE,
});
