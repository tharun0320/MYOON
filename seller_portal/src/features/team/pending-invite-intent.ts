/**
 * Ephemeral in-memory storage for pending invitation acceptance across synthetic sign-in redirects.
 *
 * Security invariants (M5):
 * - Secrets are NEVER written to `localStorage`, `sessionStorage`, or cookies.
 * - Invitation tokens extracted from URL fragments (`#token=...`) or query parameters (`?token=...`)
 *   are immediately scrubbed from the browser URL bar.
 * - Stashed intent is cleared upon consumption, sign-out, account change, acceptance, or rejection.
 */
export interface PendingInviteIntent {
  readonly storeId: string;
  readonly token: string;
}

export interface ParsedInviteUrlParams {
  readonly storeId: string;
  readonly token: string;
  readonly hasUrlParams: boolean;
}

let stashedIntent: PendingInviteIntent | null = null;

export function parseInviteParamsFromUrl(search: string, hash: string): ParsedInviteUrlParams {
  const hashQuery = hash.startsWith('#') ? hash.slice(1) : hash;
  const hashParams = new URLSearchParams(hashQuery);
  const searchParams = new URLSearchParams(search);

  const hasUrlParams =
    hashParams.has('storeId') ||
    hashParams.has('token') ||
    searchParams.has('storeId') ||
    searchParams.has('token');

  return {
    storeId: hashParams.get('storeId') ?? searchParams.get('storeId') ?? '',
    token: hashParams.get('token') ?? searchParams.get('token') ?? '',
    hasUrlParams,
  };
}

export function sanitizeSearchWithoutToken(search: string): string {
  if (!search) return '';
  const params = new URLSearchParams(search);
  if (!params.has('token')) return search;
  params.delete('token');
  const next = params.toString();
  return next ? `?${next}` : '';
}

export function stashInviteIntent(intent: PendingInviteIntent): void {
  stashedIntent = { storeId: intent.storeId, token: intent.token };
}

export function peekStashedInviteIntent(): PendingInviteIntent | null {
  return stashedIntent;
}

export function clearStashedInviteIntent(): void {
  stashedIntent = null;
}

export function scrubAcceptInviteBrowserUrl(): void {
  if (typeof window === 'undefined') return;
  if (window.location.pathname === '/accept-invite' && (window.location.search || window.location.hash)) {
    window.history.replaceState(window.history.state, '', '/accept-invite');
  }
}
