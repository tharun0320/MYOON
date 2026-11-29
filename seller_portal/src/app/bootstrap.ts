import type { BackendMode } from './config';
import { createNotConfiguredRepositories } from './not-configured-repositories';
import type { SellerRepositories } from './repositories';

/**
 * The only module allowed to import fixtures (enforced by ESLint). The fixture
 * code is gated behind non-production / explicit fixture mode and loaded with a
 * dynamic import so production builds completely exclude it.
 */
export async function createRepositories(mode: BackendMode): Promise<SellerRepositories> {
  if ((!import.meta.env.PROD || import.meta.env.MODE === 'fixtures') && mode === 'fixtures') {
    const { createFixtureRepositories } = await import('../fixtures');
    return createFixtureRepositories();
  }
  // Step 01B: local Supabase is development-only; `!PROD` is statically false in a release build,
  // so this chunk is dropped from it. Any failure here fails closed; it never falls back to fixtures.
  if (!import.meta.env.PROD && mode === 'local-supabase') {
    const { createLocalSupabaseRepositories } = await import('../local-supabase');
    return createLocalSupabaseRepositories({
      url: import.meta.env.VITE_MYOON_SUPABASE_URL,
      publishableKey: import.meta.env.VITE_MYOON_SUPABASE_PUBLISHABLE_KEY,
    });
  }
  return createNotConfiguredRepositories();
}
