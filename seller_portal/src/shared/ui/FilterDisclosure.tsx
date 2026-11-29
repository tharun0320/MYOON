import { useId, useRef, useState, type KeyboardEvent, type ReactNode } from 'react';

/**
 * List filters that collapse behind a "Filters" button on phones (below 768px) so the first
 * records come into view sooner. At 768px and wider the button is hidden and the filters stay
 * inline (components.css). The wrapper is `display: contents`, so the page toolbar lays out the
 * button and the filter group as its own children.
 */
export function FilterDisclosure({ className, activeCount, children }: {
  /** Class of the existing filter group, such as `ord-filters`. */
  className: string;
  /** Filters inside the group that differ from their defaults (search is outside the group). */
  activeCount: number;
  children: ReactNode;
}) {
  const [open, setOpen] = useState(false);
  const id = useId();
  const toggle = useRef<HTMLButtonElement>(null);

  function onKeyDown(event: KeyboardEvent<HTMLDivElement>) {
    // Escape only collapses when the button is showing, i.e. on a phone.
    if (event.key !== 'Escape' || !open || toggle.current?.offsetParent == null) return;
    event.stopPropagation();
    setOpen(false);
    toggle.current.focus();
  }

  return (
    <div className="filter-disclosure" data-open={open} onKeyDown={onKeyDown}>
      <button
        ref={toggle}
        type="button"
        className="btn btn--secondary filter-disclosure__toggle"
        aria-expanded={open}
        aria-controls={id}
        // Explicit name: inline text pieces otherwise join as "Filters 2active". Starts with the visible label.
        aria-label={activeCount > 0 ? `Filters, ${String(activeCount)} active` : undefined}
        onClick={() => { setOpen(!open); }}
      >
        Filters
        {activeCount > 0 ? <span className="filter-disclosure__count num">{activeCount}</span> : null}
      </button>
      <div id={id} className={className}>{children}</div>
    </div>
  );
}
