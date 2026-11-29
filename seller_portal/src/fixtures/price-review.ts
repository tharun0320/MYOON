import type { PriceChangeReviewStatus } from '@myoon/contracts';

/**
 * FIXTURE SIMULATION ONLY — not a MYOON rule.
 *
 * Which price changes MYOON holds for review is an open business decision and
 * will be decided by the server. These numbers exist only so the fixture
 * preview can show both outcomes (immediate and held for review). They are not
 * part of the shared contract and the browser never evaluates them.
 */
export const SIMULATED_PRICE_REVIEW = {
  /** Increases above this percentage of the effective price are held. */
  maxIncreasePercent: 50,
  /** Decreases above this percentage of the effective price are held. */
  maxDecreasePercent: 30,
} as const;

export function simulatedPriceReview(effectivePricePaise: number | null, proposedPricePaise: number): PriceChangeReviewStatus {
  if (effectivePricePaise === null || effectivePricePaise <= 0) return 'immediate';
  const changePercent = ((proposedPricePaise - effectivePricePaise) / effectivePricePaise) * 100;
  if (changePercent > SIMULATED_PRICE_REVIEW.maxIncreasePercent) return 'requires_review';
  if (-changePercent > SIMULATED_PRICE_REVIEW.maxDecreasePercent) return 'requires_review';
  return 'immediate';
}
