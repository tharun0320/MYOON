import '@fontsource-variable/instrument-sans/index.css';
import '@fontsource-variable/fraunces/index.css';
import '@fontsource-variable/fraunces/wght-italic.css';
import './styles/tokens.css';
import './styles/base.css';
import './styles/components.css';
import './styles/screens.css';

import { StrictMode } from 'react';
import { createRoot } from 'react-dom/client';
import { HashRouter, Navigate, Route, Routes, useParams } from 'react-router';
import { AccountScreen } from './screens/Account';
import { BankScreen } from './screens/Bank';
import { BoutiqueScreen } from './screens/Boutique';
import { BusinessScreen } from './screens/Business';
import { LocationScreen } from './screens/Location';
import { ReviewScreen } from './screens/Review';
import { WelcomeScreen } from './screens/Welcome';
import { PreviewProvider, usePreview } from './state/PreviewContext';

const SCREENS = [AccountScreen, BusinessScreen, BoutiqueScreen, LocationScreen, BankScreen, ReviewScreen, WelcomeScreen];

function StepRoute() {
  const { n } = useParams();
  const { draft } = usePreview();
  const step = Number(n);
  const home = draft.submitted ? 7 : Math.min(draft.furthest, 6);

  // A submitted application is locked (existing rule: no edits while under review), and
  // nobody reaches a later step, or the submitted state, by typing a URL.
  if (!Number.isInteger(step) || step < 1 || step > 7) return <Navigate to={`/step/${home}`} replace />;
  if (draft.submitted && step !== 7) return <Navigate to="/step/7" replace />;
  if (!draft.submitted && (step === 7 || step > draft.furthest)) return <Navigate to={`/step/${home}`} replace />;

  const Screen = SCREENS[step - 1];
  return Screen ? <Screen key={step} /> : null;
}

function Home() {
  const { draft } = usePreview();
  return <Navigate to={`/step/${draft.submitted ? 7 : Math.min(draft.furthest, 6)}`} replace />;
}

const root = document.getElementById('root');
if (root) {
  createRoot(root).render(
    <StrictMode>
      <HashRouter>
        <PreviewProvider>
          <Routes>
            <Route path="/step/:n" element={<StepRoute />} />
            <Route path="*" element={<Home />} />
          </Routes>
        </PreviewProvider>
      </HashRouter>
    </StrictMode>,
  );
}
