import { useRouteError } from 'react-router';
import { ErrorState } from '../shared/ui/States';
import { CenteredLayout } from './layout/CenteredLayout';

/** Last-resort boundary for render errors inside the router. */
export function RouteErrorPage() {
  const error = useRouteError();
  return (
    <CenteredLayout>
      <ErrorState
        error={error}
        onRetry={() => {
          window.location.reload();
        }}
      />
    </CenteredLayout>
  );
}
