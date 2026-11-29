import type { ReactNode } from 'react';
import { Link } from 'react-router';
import { BrandMark } from './Brand';
import { FixtureBanner } from './FixtureBanner';

/** Frame for pages outside a store: application, store picker, guard states. */
/**
 * `workspace` is for the brief guard states in front of a store (/s/...): they use the store
 * workspace type (Inter), so a store page does not download the onboarding fonts just for them.
 */
export function CenteredLayout({ children, wide = false, workspace = false }: { children: ReactNode; wide?: boolean; workspace?: boolean }) {
  return (
    <div className={workspace ? 'centered centered--workspace' : 'centered'}>
      <a className="skip-link" href="#main">
        Skip to content
      </a>
      <FixtureBanner />
      <header className="centered__bar">
        <Link to="/" className="centered__home">
          <BrandMark />
        </Link>
      </header>
      <main id="main" className={wide ? 'centered__main centered__main--wide' : 'centered__main'} tabIndex={-1}>
        {children}
      </main>
    </div>
  );
}
