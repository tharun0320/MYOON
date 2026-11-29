/**
 * Typed repository errors shared by every MYOON web app.
 *
 * The SQLSTATE mapping follows the codes the Orders proposals actually raise
 * (42501, 22023, 55000, 40001) and the HTTP mapping documented in
 * customer_app/docs/MYOON_ORDERS_POSTGREST_COMPATIBILITY.md, summarised in the
 * S0 report section 9.5. 40P01 is included because Proposal 020 handles it.
 */
export const REPOSITORY_ERROR_KINDS = [
  'unauthenticated',
  'unauthorised',
  'not_found',
  'invalid',
  'business_rule',
  'conflict',
  'unreachable',
  'not_configured',
  'unknown',
] as const;
export type RepositoryErrorKind = (typeof REPOSITORY_ERROR_KINDS)[number];

export interface RepositoryErrorOptions {
  readonly sqlState?: string;
  readonly code?: string;
  readonly retryable?: boolean;
  readonly cause?: unknown;
}

export class RepositoryError extends Error {
  readonly kind: RepositoryErrorKind;
  readonly sqlState: string | undefined;
  /** Business status code from an RPC JSON body, e.g. `ALREADY_IN_TARGET_STATUS`. */
  readonly code: string | undefined;
  /** Whether repeating the call with the same request id is safe and useful. */
  readonly retryable: boolean;

  constructor(kind: RepositoryErrorKind, message: string, options: RepositoryErrorOptions = {}) {
    super(message, options.cause === undefined ? undefined : { cause: options.cause });
    this.name = 'RepositoryError';
    this.kind = kind;
    this.sqlState = options.sqlState;
    this.code = options.code;
    this.retryable = options.retryable ?? (kind === 'conflict' || kind === 'unreachable');
  }
}

export function isRepositoryError(value: unknown): value is RepositoryError {
  return value instanceof RepositoryError;
}

const SQLSTATE_KIND: Readonly<Record<string, RepositoryErrorKind>> = {
  '42501': 'unauthorised',
  '22023': 'invalid',
  '23514': 'invalid',
  '23505': 'conflict',
  '55000': 'business_rule',
  '40001': 'conflict',
  '40P01': 'conflict',
  P0002: 'not_found',
};

/** Maps a PostgreSQL SQLSTATE to a typed error. Unknown codes fail closed to `unknown`, never retryable. */
export function repositoryErrorFromSqlState(sqlState: string, message: string, cause?: unknown): RepositoryError {
  const kind = SQLSTATE_KIND[sqlState] ?? 'unknown';
  return new RepositoryError(kind, message, { sqlState, cause });
}

/** Maximum automatic retries for a `conflict`, always reusing the same request id (S0 9.5). */
export const MAX_CONFLICT_RETRIES = 2;

/** Default user-facing wording. Screens may override with something more specific. */
export function describeRepositoryError(error: RepositoryError): { title: string; detail: string } {
  switch (error.kind) {
    case 'unauthenticated':
      return { title: 'Sign in to continue', detail: 'Your session has ended or you are not signed in.' };
    case 'unauthorised':
      return {
        title: 'You do not have access to this',
        detail: 'Your role in this store does not allow this action. Ask the store owner if you need it.',
      };
    case 'not_found':
      return { title: 'Not found', detail: 'This item does not exist or is not available to your account.' };
    case 'invalid':
      return { title: 'Check the details', detail: error.message };
    case 'business_rule':
      return { title: 'This cannot be done right now', detail: error.message };
    case 'conflict':
      return {
        title: 'Updated elsewhere',
        detail: 'Someone else changed this at the same time. The latest data has been loaded.',
      };
    case 'unreachable':
      return {
        title: 'Could not reach MYOON',
        detail: 'Check your connection and try again. Nothing was changed on this screen.',
      };
    case 'not_configured':
      return { title: 'Not connected yet', detail: error.message };
    case 'unknown':
      return { title: 'Something went wrong', detail: 'The request failed for an unexpected reason. Try again.' };
  }
}
