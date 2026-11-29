/**
 * Three compositions for the same account-entry form. Each holds the same working flow,
 * so they can be compared on layout alone.
 */
import { BrandMark, LinkButton } from '../../foundation/ui';
import { EntryForm } from './EntryForm';
import type { EntryFlow } from './flow';

function Switch({ flow }: { flow: EntryFlow }) {
  return (
    <p className="entry-switch">
      {flow.copy.switchPrompt} <LinkButton onClick={flow.switchMode}>{flow.copy.switchAction}</LinkButton>
    </p>
  );
}

/** A. Minimal Editorial: type on the canvas, the form on one white column. */
export function DirectionA({ flow }: { flow: EntryFlow }) {
  return (
    <div className="a">
      <header className="a__brand">
        <BrandMark />
      </header>
      <div className="a__statement">
        <h1 className="q-display a__title">{flow.copy.title}</h1>
        <p className="a__lede">{flow.copy.lede}</p>
      </div>
      <main className="a__panel">
        <div className="a__form">
          <h2 className="entry-title">{flow.copy.formTitle}</h2>
          <EntryForm flow={flow} />
          <Switch flow={flow} />
        </div>
        {flow.mode === 'create' ? <p className="a__meta">Step 1 of 7</p> : null}
      </main>
    </div>
  );
}

const STEPS = { create: ['Number', 'Code', 'Email'], signin: ['Number', 'Code'] } as const;
const STEP_INDEX = { number: 0, code: 1, email: 2, missing: 1, done: 3 } as const;

/** B. Contemporary Commerce: one bordered panel, a mode control and numbered steps. */
export function DirectionB({ flow }: { flow: EntryFlow }) {
  const current = STEP_INDEX[flow.stage];
  return (
    <div className="b">
      <header className="b__brand">
        <BrandMark />
      </header>
      <main className="b__card">
        <div className="b__modes" role="group" aria-label="Account">
          <button type="button" aria-pressed={flow.mode === 'create'} onClick={flow.mode === 'create' ? undefined : flow.switchMode}>
            Create account
          </button>
          <button type="button" aria-pressed={flow.mode === 'signin'} onClick={flow.mode === 'signin' ? undefined : flow.switchMode}>
            Sign in
          </button>
        </div>
        <h1 className="b__title">{flow.copy.title}</h1>
        <p className="b__lede">{flow.copy.lede}</p>
        <ol className="b__steps">
          {STEPS[flow.mode].map((label, index) => (
            <li key={label} className={index < current ? 'is-done' : index === current ? 'is-current' : undefined} aria-current={index === current ? 'step' : undefined}>
              <span className="b__stepno">{index + 1}</span>
              {label}
            </li>
          ))}
        </ol>
        <EntryForm flow={flow} />
      </main>
      {flow.mode === 'create' ? <p className="b__meta">Step 1 of 7 of seller onboarding</p> : null}
    </div>
  );
}

/** C. Fashion Studio: a colour-blocked plate carries the brand and the statement. */
export function DirectionC({ flow }: { flow: EntryFlow }) {
  return (
    <div className="c">
      <header className="c__plate">
        <div className="c__block">
          <BrandMark inverse />
          <h1 className="q-display c__title">{flow.copy.title}</h1>
        </div>
      </header>
      <main className="c__main">
        <div className="c__form">
          <h2 className="entry-title">{flow.copy.formTitle}</h2>
          <p className="c__lede">{flow.copy.lede}</p>
          <EntryForm flow={flow} />
          <Switch flow={flow} />
        </div>
      </main>
    </div>
  );
}
