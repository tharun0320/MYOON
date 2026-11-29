import { useNavigate } from 'react-router';
import { STEPS } from '../state/draft';
import { usePreview } from '../state/PreviewContext';
import { Icon } from './Icon';

/**
 * One list, two presentations: a vertical step list in the desktop rail, and seven equal
 * segments under the mobile header (labels stay available to screen readers).
 */
export function ProgressNav({ current }: { current: number }) {
  const { draft } = usePreview();
  const navigate = useNavigate();
  const currentMeta = STEPS[current - 1];

  return (
    <nav className="progress" aria-label="Application progress">
      <p className="progress__now">{currentMeta?.title}</p>
      <ol className="progress__list">
        {STEPS.map((s) => {
          const done = draft.submitted ? s.n < 7 : s.n < current || (s.n < draft.furthest && s.n !== current);
          const isCurrent = s.n === current;
          const reachable = !draft.submitted && !isCurrent && s.n <= draft.furthest && s.n < 7;
          const state = isCurrent ? 'current' : done ? 'done' : 'upcoming';
          const inner = (
            <>
              <span className="progress__num" aria-hidden="true">
                {done ? <Icon name="check" size={14} /> : s.n}
              </span>
              <span className="progress__label">
                {s.title}
                <span className="sr-only">{done ? ', completed' : isCurrent ? ', current step' : ', not started'}</span>
              </span>
            </>
          );
          return (
            <li key={s.id} className={`progress__item is-${state}`} aria-current={isCurrent ? 'step' : undefined}>
              {reachable ? (
                <button type="button" className="progress__link" onClick={() => void navigate(`/step/${s.n}`)}>
                  {inner}
                </button>
              ) : (
                <span className="progress__link">{inner}</span>
              )}
            </li>
          );
        })}
      </ol>
    </nav>
  );
}
