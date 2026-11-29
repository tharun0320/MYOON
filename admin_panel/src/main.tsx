import { createRoot } from 'react-dom/client';
import { BrowserRouter } from 'react-router';
import '@fontsource-variable/fraunces';
import '@fontsource-variable/instrument-sans';
import { App } from './App';
import { adminConfig, readPasswordLink } from './guard';
import './styles.css';

const config = __ADMIN_DEV_AUTH__ ? adminConfig(window.location.origin, __ADMIN_SUPABASE_URL__, __ADMIN_SUPABASE_KEY__) : null;
let passwordLink = readPasswordLink(new URL(window.location.href), (path) => { window.history.replaceState(null, '', path); });
const initialLink = passwordLink ? { type: passwordLink.type, available: Boolean(passwordLink.tokenHash) } : null;
function claimPasswordLink() {
  const link = passwordLink;
  passwordLink = null;
  return link;
}

const api = __ADMIN_DEV_AUTH__ && config ? (await import('./api')).createAdminApi(config) : null;
const container = document.getElementById('root');
if (!container) throw new Error('MYOON Admin root is missing.');
createRoot(container).render(
  <BrowserRouter>
    <App api={api} passwordLink={initialLink} claimPasswordLink={claimPasswordLink} />
  </BrowserRouter>,
);
