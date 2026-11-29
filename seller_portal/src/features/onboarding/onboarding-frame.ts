/** Shared by the onboarding screens (see presentation/OnboardingFrame.tsx). */

/** The seven onboarding screens, as approved (2026-11-15). */
export const ONBOARDING_STEPS = [
  'Create account',
  'Business and tax',
  'Store profile',
  'Location and hours',
  'Bank and payouts',
  'Agreement and review',
  'Getting started',
] as const;

export const describedBy = (id: string, error: string | undefined, hasHint: boolean) =>
  [error !== undefined ? `${id}-error` : null, hasHint ? `${id}-hint` : null].filter((part) => part !== null).join(' ') || undefined;
