import { createContext, use } from 'react';
import type { SellerSession } from '../features/auth/domain/session-repository';

export const SessionContext = createContext<SellerSession | null>(null);

export function useRequiredSession(): SellerSession {
  const session = use(SessionContext);
  if (session === null) throw new Error('useRequiredSession must be used under <RequireSession>.');
  return session;
}
