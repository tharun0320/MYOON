import { StrictMode } from 'react';
import { createRoot } from 'react-dom/client';
import { createBrowserRouter } from 'react-router';
import { RouterProvider } from 'react-router/dom';
import '@fontsource-variable/instrument-sans';
import '@fontsource-variable/fraunces';
import './shared/styles/tokens.css';
import './shared/styles/base.css';
import './shared/styles/components.css';
import './shared/styles/shell.css';
import './shared/styles/pages.css';
import './shared/styles/dashboard.css';
import './shared/styles/products.css';
import './shared/styles/inventory.css';
import './shared/styles/orders.css';
import './shared/styles/store.css';
import './shared/styles/onboarding.css';
import { AppProviders } from './app/App';
import { createRepositories } from './app/bootstrap';
import { BACKEND_MODE } from './app/config';
import { routes } from './app/routes';

async function start() {
  const container = document.getElementById('root');
  if (container === null) throw new Error('Missing #root element');
  const repositories = await createRepositories(BACKEND_MODE);
  const router = createBrowserRouter(routes);
  createRoot(container).render(
    <StrictMode>
      <AppProviders repositories={repositories}>
        <RouterProvider router={router} />
      </AppProviders>
    </StrictMode>,
  );
}

void start();
