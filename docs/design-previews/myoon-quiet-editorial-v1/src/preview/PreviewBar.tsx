import { SIM_ACCOUNTS, type SimAccount } from '../entry/flow';
import './preview.css';

/**
 * Preview-only controls. Not part of the design: it says what is simulated and lets a
 * reviewer choose which account the simulated server finds for the number.
 */
export function PreviewBar({ sim, onSim, route }: { sim: SimAccount; onSim: (next: SimAccount) => void; route: string }) {
  const links = [
    { hash: '', label: 'Screen 1' },
    { hash: 'a', label: 'A' },
    { hash: 'b', label: 'B' },
    { hash: 'c', label: 'C' },
  ];
  return (
    <aside className="preview" aria-label="Design preview controls">
      <p className="preview__text">
        <strong>Design preview.</strong> SMS and sign-in are simulated.
      </p>
      <label className="preview__sim">
        <span>This number has</span>
        <select value={sim} onChange={(e) => onSim(e.target.value as SimAccount)}>
          {SIM_ACCOUNTS.map((a) => (
            <option key={a.id} value={a.id}>
              {a.label}
            </option>
          ))}
        </select>
      </label>
      <nav className="preview__nav" aria-label="Layout directions">
        {links.map((l) => (
          <a key={l.label} href={`#/${l.hash}`} aria-current={route === l.hash ? 'page' : undefined}>
            {l.label}
          </a>
        ))}
      </nav>
    </aside>
  );
}
