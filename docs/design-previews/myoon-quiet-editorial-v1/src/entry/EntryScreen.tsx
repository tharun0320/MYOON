/**
 * Screen 1 — seller account entry. The chosen direction (A, Minimal Editorial), refined.
 *
 * Composition: the canvas carries the brand and one display heading; a single white column
 * carries the form. Nothing else is on the page.
 */
import { BrandMark, LinkButton } from '../../foundation/ui';
import { EntryForm } from './EntryForm';
import type { EntryFlow } from './flow';

const FORM_TITLE = { create: 'Create your seller account', signin: 'Sign in to your seller account' } as const;
/** Line breaks are set by hand: a display heading should not re-break by accident at each width. */
const TITLE_LINES = { create: ['Open your', 'boutique', 'on MYOON.'], signin: ['Welcome back.'] } as const;
const SWITCH = {
  create: { prompt: 'Already selling on MYOON?', action: 'Sign in' },
  signin: { prompt: 'New to MYOON?', action: 'Create account' },
} as const;

export function EntryScreen({ flow }: { flow: EntryFlow }) {
  const other = SWITCH[flow.mode];
  // A result (signed in, account ready, no account found) brings its own title.
  const asking = flow.stage === 'number' || flow.stage === 'code' || flow.stage === 'email';
  return (
    <div className="s1">
      <header className="s1__header">
        <BrandMark />
        <p className="s1__switch">
          <span className="s1__prompt">{other.prompt} </span>
          <LinkButton onClick={flow.switchMode}>{other.action}</LinkButton>
        </p>
      </header>

      <div className="s1__statement">
        <h1 className="q-display s1__title">
          {TITLE_LINES[flow.mode].map((line) => (
            <span key={line}>{line} </span>
          ))}
        </h1>
      </div>

      <main className="s1__panel">
        <div className="s1__form">
          {asking ? <h2 className="entry-title">{FORM_TITLE[flow.mode]}</h2> : null}
          <EntryForm flow={flow} />
        </div>
        <p className="s1__meta">{flow.mode === 'create' ? 'Step 1 of 7' : ''}</p>
      </main>
    </div>
  );
}
