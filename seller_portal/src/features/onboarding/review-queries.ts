import { useQuery } from '@tanstack/react-query';
import { useRepositories } from '../../app/repositories';
import { useRequiredSession } from '../../app/session-context';

/**
 * What Screens 2–5 saved outside the application record, with the same query keys those
 * screens use, so values are shared. Each port returns masked values only (PAN, account number).
 */
export function useSavedDetails(enabled = true) {
  const { taxIdentity, storeProfile, storeLocation, bankDetails } = useRepositories();
  const { userId } = useRequiredSession();
  return [
    useQuery({ queryKey: ['tax-identity', userId], queryFn: () => taxIdentity.get(), retry: false, enabled }),
    useQuery({ queryKey: ['store-profile', userId], queryFn: () => storeProfile.get(), retry: false, enabled }),
    useQuery({ queryKey: ['store-location', userId], queryFn: () => storeLocation.get(), retry: false, enabled }),
    useQuery({ queryKey: ['bank-details', userId], queryFn: () => bankDetails.get(), retry: false, enabled }),
  ] as const;
}
