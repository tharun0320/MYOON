import '../foundation/tokens.css';
import '../foundation/base.css';
import '../foundation/components.css';
import './entry/entry.css';

import { StrictMode, useState, useSyncExternalStore } from 'react';
import { createRoot } from 'react-dom/client';
import { DirectionA, DirectionB, DirectionC } from './entry/Directions';
import { EntryScreen } from './entry/EntryScreen';
import { useEntryFlow, type SimAccount } from './entry/flow';
import { PreviewBar } from './preview/PreviewBar';

const subscribe = (notify: () => void) => {
  window.addEventListener('hashchange', notify);
  return () => window.removeEventListener('hashchange', notify);
};
const readRoute = () => window.location.hash.replace(/^#\/?/, '').split('?')[0] ?? '';

const LAYOUTS = { '': EntryScreen, a: DirectionA, b: DirectionB, c: DirectionC } as const;

function Page({ route, sim }: { route: keyof typeof LAYOUTS; sim: SimAccount }) {
  const flow = useEntryFlow(sim);
  const Layout = LAYOUTS[route];
  return <Layout flow={flow} />;
}

function App() {
  const raw = useSyncExternalStore(subscribe, readRoute);
  const route = (raw in LAYOUTS ? raw : '') as keyof typeof LAYOUTS;
  const [sim, setSim] = useState<SimAccount>('none');
  return (
    <div className="preview-space">
      <Page key={route} route={route} sim={sim} />
      <PreviewBar sim={sim} onSim={setSim} route={route} />
    </div>
  );
}

const container = document.getElementById('root');
if (container === null) throw new Error('Missing #root element');
createRoot(container).render(
  <StrictMode>
    <App />
  </StrictMode>,
);
