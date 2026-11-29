import { describeRepositoryError, isRepositoryError } from '@myoon/contracts';

export interface InventoryErrorView {
  /** `conflict` = the data changed under the seller; the list has been reloaded. */
  tone: 'conflict' | 'error';
  message: string;
  /**
   * true when the server gave a final answer, so the next attempt is a new request
   * and must use a new request id. false for network failures, where retrying with
   * the same id is what makes the retry safe.
   */
  newRequestId: boolean;
}

export function describeInventoryError(error: unknown, subject: 'stock' | 'offer'): InventoryErrorView {
  if (!isRepositoryError(error)) {
    return { tone: 'error', message: 'Something went wrong and nothing was saved. Try again.', newRequestId: false };
  }
  if (error.code === 'REVISION_MISMATCH') {
    return {
      tone: 'conflict',
      message:
        subject === 'stock'
          ? 'This stock was changed somewhere else after you opened it. The latest count is now shown; check it and save again.'
          : 'This offer was changed somewhere else after you opened it. The latest price is now shown; check it and confirm again.',
      newRequestId: true,
    };
  }
  if (error.code === 'IDEMPOTENCY_KEY_REUSED') {
    return {
      tone: 'error',
      message: 'This form was already used to send a different change, so nothing was saved. Check the values and save again.',
      newRequestId: true,
    };
  }
  if (error.kind === 'unreachable' || error.kind === 'unknown') {
    const { title, detail } = describeRepositoryError(error);
    return { tone: 'error', message: `${title} ${detail}`, newRequestId: false };
  }
  return { tone: 'error', message: error.message, newRequestId: true };
}
