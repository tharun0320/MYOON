import { createContext, use } from 'react';

/**
 * Clock provider used by Store Hours & Closures UI so automated tests can
 * deterministically assert timezone, midnight rollover, and boundary behavior
 * without relying on the host OS clock or timezone.
 */
export const StoreClockContext = createContext<() => Date>(() => new Date());

export function useStoreClock(): () => Date {
  return use(StoreClockContext);
}
