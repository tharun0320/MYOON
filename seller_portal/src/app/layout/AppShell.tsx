import { useId, useState } from 'react';
import { NavLink, Outlet, useMatches } from 'react-router';
import { canViewAnalytics } from '../../features/analytics/domain/analytics-access';
import { useSignOut } from '../../features/auth/session-queries';
import { useDashboardQuery } from '../../features/dashboard/dashboard-queries';
import { canViewPaymentsHint } from '../../features/payments/domain/payments-access';
import { useActiveStore } from '../../features/stores/active-store';
import { canReadHelp } from '../../features/support/domain/support-access';
import { Icon } from '../../shared/ui/Icon';
import { BrandMark } from './Brand';
import { FixtureBanner } from './FixtureBanner';
import { NAV_ITEMS, type NavItem } from './nav-items';
import { StoreSwitcher } from './StoreSwitcher';

/**
 * A store route that puts its page title in the shell header (the Overview does; other pages
 * keep their own page header). Set as the route's `handle`.
 */
export interface ShellHeading {
  readonly shellTitle: string;
  readonly shellSubtitle?: string;
}

function useVisibleNav(): readonly NavItem[] {
  const { can, membership } = useActiveStore();
  return NAV_ITEMS.filter((item) => {
    if (item.requiresPayments === true) return canViewPaymentsHint(membership.role, membership.storeStatus);
    if (item.requiresAnalytics === true) return canViewAnalytics(membership);
    if (item.requiresSupportHelp === true) return canReadHelp(membership);
    return item.requires === undefined || can(item.requires);
  });
}

function navTarget(basePath: string, item: NavItem): string {
  return item.path === '' ? basePath : `${basePath}/${item.path}`;
}

/** Orders waiting for the seller, from the dashboard summary (same cached query as the Overview). */
function useWaitingOrders(): number {
  const { can } = useActiveStore();
  const summary = useDashboardQuery();
  if (!can('orders.view_and_advance')) return 0;
  return summary.data?.orders.awaitingAction ?? 0;
}

function Sidebar() {
  const { basePath } = useActiveStore();
  const items = useVisibleNav();
  const waiting = useWaitingOrders();
  return (
    <aside className="sidebar">
      <div className="sidebar__brand">
        <BrandMark />
      </div>
      <nav aria-label="Store sections" className="sidebar__nav">
        <ul>
          {items.map((item) => (
            <li key={item.path} className={item.startsGroup === true ? 'sidebar__group-start' : undefined}>
              <NavLink to={navTarget(basePath, item)} end={item.path === ''} className="sidebar__link" aria-label={item.label}>
                <Icon name={item.icon} />
                <span className="sidebar__label">{item.label}</span>
                <span className="sidebar__short" aria-hidden="true">
                  {item.shortLabel}
                </span>
              </NavLink>
              {/* Outside the link so its name stays its visible label; the Overview states the count in words. */}
              {item.path === 'orders' && waiting > 0 ? (
                <span className="sidebar__count num" aria-hidden="true">
                  {waiting}
                </span>
              ) : null}
            </li>
          ))}
        </ul>
      </nav>
    </aside>
  );
}

function MobileNav() {
  const { basePath } = useActiveStore();
  const items = useVisibleNav();
  const [moreOpen, setMoreOpen] = useState(false);
  const sheetId = useId();
  const signOut = useSignOut();
  const primary = items.filter((item) => item.primaryOnPhone);
  const secondary = items.filter((item) => !item.primaryOnPhone);
  const close = () => {
    setMoreOpen(false);
  };

  return (
    <>
      {moreOpen ? (
        <div className="sheet" id={sheetId} role="dialog" aria-modal="false" aria-label="More sections">
          <ul className="sheet__list">
            {secondary.map((item) => (
              <li key={item.path}>
                <NavLink to={navTarget(basePath, item)} className="sheet__link" onClick={close}>
                  <Icon name={item.icon} />
                  {item.label}
                </NavLink>
              </li>
            ))}
            <li>
              <NavLink to="/select-store" className="sheet__link" onClick={close}>
                <Icon name="store" />
                All stores
              </NavLink>
            </li>
            <li>
              <button
                type="button"
                className="sheet__link"
                onClick={() => {
                  signOut.mutate();
                }}
              >
                <Icon name="signOut" />
                Sign out
              </button>
            </li>
          </ul>
        </div>
      ) : null}
      <nav className="mobile-nav" aria-label="Store sections">
        <ul>
          {primary.map((item) => (
            <li key={item.path}>
              <NavLink
                to={navTarget(basePath, item)}
                end={item.path === ''}
                className="mobile-nav__link"
                aria-label={item.label}
                onClick={close}
              >
                <Icon name={item.icon} size={22} />
                <span>{item.shortLabel}</span>
              </NavLink>
            </li>
          ))}
          <li>
            <button
              type="button"
              className="mobile-nav__link"
              aria-expanded={moreOpen}
              aria-controls={sheetId}
              onClick={() => {
                setMoreOpen((open) => !open);
              }}
            >
              <Icon name={moreOpen ? 'close' : 'more'} size={22} />
              <span>More</span>
            </button>
          </li>
        </ul>
      </nav>
    </>
  );
}

/** Title and one line of context when a route puts its heading in the shell header. */
function ShellPageHeading({ title, subtitle }: { title: string; subtitle?: string | undefined }) {
  const { membership } = useActiveStore();
  const summary = useDashboardQuery();
  if (subtitle !== undefined) {
    return (
      <div className="topbar__heading">
        <h1 className="topbar__title">{title}</h1>
        <p className="topbar__line">{subtitle.replace('{store}', membership.storeName)}</p>
      </div>
    );
  }
  const openState = summary.data?.openState;
  let line = `Here’s what’s happening with ${membership.storeName}.`;
  if (openState !== undefined) {
    line = openState.isOpenNow
      ? `${membership.storeName} is open now${openState.todayHours !== null ? `, ${openState.todayHours}` : ''}.`
      : `${membership.storeName} is closed now.`;
  }
  return (
    <div className="topbar__heading">
      <h1 className="topbar__title">{title}</h1>
      <p className="topbar__line">
        {line}
        {openState?.exceptionNote != null ? <span className="topbar__note"> {openState.exceptionNote}</span> : null}
      </p>
    </div>
  );
}

/** Its own component: its pending state re-renders only this button, not the header's live data. */
function SignOutButton() {
  const signOut = useSignOut();
  return (
    <button
      type="button"
      className="topbar__icon-btn"
      aria-label="Sign out"
      title="Sign out"
      onClick={() => {
        signOut.mutate();
      }}
      disabled={signOut.isPending}
    >
      <Icon name="signOut" size={20} />
    </button>
  );
}

function TopBar() {
  const { session } = useActiveStore();
  const handle = useMatches().at(-1)?.handle as Partial<ShellHeading> | undefined;
  return (
    <header className="topbar">
      <div className="topbar__brand">
        <BrandMark />
      </div>
      {handle?.shellTitle !== undefined ? <ShellPageHeading title={handle.shellTitle} subtitle={handle.shellSubtitle} /> : null}
      <div className="topbar__end">
        <StoreSwitcher />
        <div className="topbar__account">
          <span className="topbar__avatar" aria-hidden="true" title={session.displayLabel}>
            {session.displayLabel.slice(0, 1).toUpperCase()}
          </span>
          <span className="visually-hidden">Signed in as {session.displayLabel}</span>
          {session.kind === 'fixture' ? <span className="topbar__tag">fixture</span> : null}
          <SignOutButton />
        </div>
      </div>
    </header>
  );
}

/** Store-scoped shell: sidebar (desktop), icon rail (tablet), bottom bar (phone). */
export function AppShell() {
  return (
    <div className="shell">
      <a className="skip-link" href="#main">
        Skip to content
      </a>
      <div className="shell__banner">
        <FixtureBanner />
      </div>
      <Sidebar />
      <div className="shell__column">
        <TopBar />
        <main id="main" className="shell__main" tabIndex={-1}>
          <Outlet />
        </main>
      </div>
      <MobileNav />
    </div>
  );
}
