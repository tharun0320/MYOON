import type { ReactNode } from 'react';
import { CenteredLayout } from '../../../app/layout/CenteredLayout';
import { useRequiredSession } from '../../../app/session-context';
import { Button } from '../../../shared/ui/Button';
import { useSignOut } from '../../auth/session-queries';

/** Frame for `/apply` and `/apply/status`: who is signed in, and a way to sign out. */
export function ApplicantLayout({ children }: { children: ReactNode }) {
  const session = useRequiredSession();
  const signOut = useSignOut();
  return (
    <CenteredLayout wide>
      <div className="applicant-bar">
        <span>
          Signed in as <strong>{session.displayLabel}</strong>
        </span>
        <Button
          variant="ghost"
          size="sm"
          disabled={signOut.isPending}
          onClick={() => {
            signOut.mutate();
          }}
        >
          Sign out
        </Button>
      </div>
      {children}
    </CenteredLayout>
  );
}
