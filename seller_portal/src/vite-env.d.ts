/// <reference types="vite/client" />

interface ImportMetaEnv {
  /** `fixtures` (default) or `supabase`. S1A implements fixtures only. */
  readonly VITE_MYOON_SELLER_BACKEND?: string;
  /** Step 01B local mode only: must be http://127.0.0.1:54321 (checked at startup). */
  readonly VITE_MYOON_SUPABASE_URL?: string;
  /** Step 01B local mode only: the local stack's publishable key. Never a secret or service-role key. */
  readonly VITE_MYOON_SUPABASE_PUBLISHABLE_KEY?: string;
}

interface ImportMeta {
  readonly env: ImportMetaEnv;
}
