import { render } from '@testing-library/react';
import { createMemoryRouter } from 'react-router';
import { RouterProvider } from 'react-router/dom';
import { AppProviders } from '../app/App';
import { createQueryClient } from '../app/query-client';
import type { FixtureScenario, SellerRepositories } from '../app/repositories';
import { routes } from '../app/routes';
import { StoreClockContext } from '../features/store/store-clock';
import { createFixtureRepositories } from '../fixtures';

interface RenderOptions {
  persona?: string;
  scenario?: FixtureScenario;
  repositories?: SellerRepositories;
  now?: () => Date;
}

export async function renderApp(path: string, options: RenderOptions = {}) {
  const clock = options.now ?? (() => new Date());
  const repositories =
    options.repositories ??
    createFixtureRepositories(options.now ? { latencyMs: 0, now: options.now } : { latencyMs: 0 });
  if (options.persona !== undefined) await repositories.fixtureControls?.startSession(options.persona);
  if (options.scenario !== undefined) repositories.fixtureControls?.setScenario(options.scenario);
  const router = createMemoryRouter(routes, { initialEntries: [path] });
  const queryClient = createQueryClient();
  const utils = render(
    <StoreClockContext.Provider value={clock}>
      <AppProviders repositories={repositories} queryClient={queryClient}>
        <RouterProvider router={router} />
      </AppProviders>
    </StoreClockContext.Provider>,
  );
  return { ...utils, router, repositories, queryClient };
}
