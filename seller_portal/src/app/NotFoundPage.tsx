import { ButtonLink } from '../shared/ui/Button';
import { EmptyState } from '../shared/ui/States';
import { CenteredLayout } from './layout/CenteredLayout';

export function NotFoundPage() {
  return (
    <CenteredLayout>
      <EmptyState
        icon="info"
        title="This page does not exist"
        detail={<p>Check the address, or go back to your stores.</p>}
        actions={<ButtonLink to="/">Go to the seller portal</ButtonLink>}
      />
    </CenteredLayout>
  );
}
