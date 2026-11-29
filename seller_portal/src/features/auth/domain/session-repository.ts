import type { UserId } from '@myoon/contracts';

/**
 * Who is signed in. Holds identity only: no role, no store, no capability.
 * Those are resolved by the server on every call (S0 §8.1, principle 2).
 */
export interface SellerSession {
  readonly userId: UserId;
  /** What the top bar shows, e.g. an email address. */
  readonly displayLabel: string;
  /** `fixture` sessions are synthetic and must be labelled as such in the UI. */
  readonly kind: 'fixture' | 'supabase';
}

export interface SessionRepository {
  getSession(): Promise<SellerSession | null>;
  signOut(): Promise<void>;
}
