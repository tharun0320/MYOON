import { useEffect, useId, useRef, useState } from 'react';
import { Link } from 'react-router';
import { useActiveStore } from '../../features/stores/active-store';
import { Icon } from '../../shared/ui/Icon';
import { ROLE_LABELS, STORE_STATUS_LABELS } from '../../shared/lib/labels';

/**
 * Store selector (S1A placeholder). Lists the memberships returned by the
 * seller context and links to each store's dashboard. Switching store is a
 * route change, so cached data stays keyed per store.
 */
export function StoreSwitcher() {
  const { membership, context } = useActiveStore();
  const [open, setOpen] = useState(false);
  const menuId = useId();
  const rootRef = useRef<HTMLDivElement>(null);
  useEffect(() => {
    if (!open) return;
    const onPointer = (event: PointerEvent) => {
      if (rootRef.current !== null && !rootRef.current.contains(event.target as Node)) setOpen(false);
    };
    const onKey = (event: KeyboardEvent) => {
      if (event.key === 'Escape') setOpen(false);
    };
    document.addEventListener('pointerdown', onPointer);
    document.addEventListener('keydown', onKey);
    return () => {
      document.removeEventListener('pointerdown', onPointer);
      document.removeEventListener('keydown', onKey);
    };
  }, [open]);

  const others = context.memberships.filter((m) => m.isActive && m.storeId !== membership.storeId);

  return (
    <div className="switcher" ref={rootRef}>
      <button
        type="button"
        className="switcher__button"
        aria-expanded={open}
        aria-controls={menuId}
        onClick={() => {
          setOpen((value) => !value);
        }}
      >
        <span className="switcher__initial" aria-hidden="true">
          <Icon name="store" size={18} />
        </span>
        <span className="switcher__text">
          <span className="switcher__name">{membership.storeName}</span>
          <span className={`switcher__status switcher__status--${membership.storeStatus}`}>{STORE_STATUS_LABELS[membership.storeStatus]}</span>
        </span>
        <Icon name="chevronDown" size={18} />
        <span className="visually-hidden">Switch store</span>
      </button>
      {open ? (
        <div className="switcher__menu" id={menuId}>
          <p className="switcher__menu-role">
            Your role at {membership.storeName}: <strong>{ROLE_LABELS[membership.role]}</strong>
          </p>
          <p className="switcher__menu-title">Your stores</p>
          {others.length === 0 ? <p className="switcher__empty">You belong to this store only.</p> : null}
          <ul className="switcher__list">
            {others.map((m) => (
              <li key={m.storeId}>
                <Link
                  className="switcher__item"
                  to={`/s/${m.storeId}`}
                  onClick={() => {
                    setOpen(false);
                  }}
                >
                  <span>{m.storeName}</span>
                  <span className="switcher__meta">
                    {ROLE_LABELS[m.role]}, {STORE_STATUS_LABELS[m.storeStatus].toLowerCase()}
                  </span>
                </Link>
              </li>
            ))}
          </ul>
          <Link className="switcher__all" to="/select-store">
            View all stores
          </Link>
        </div>
      ) : null}
    </div>
  );
}
