import { NavLink } from 'react-router';
import { useActiveStore } from '../../stores/active-store';

import { STORE_SETTINGS_SECTIONS } from '../store-settings-labels';

export function StoreNavTabs({ canViewTax }: { canViewTax: boolean }) {
  const { basePath } = useActiveStore();

  return (
    <nav className="settings-nav" aria-label="Store settings sections">
      {STORE_SETTINGS_SECTIONS.filter(({ path }) => path !== 'business' || canViewTax).map(({ path, label }) => (
        <NavLink key={path} to={path === '' ? `${basePath}/store` : `${basePath}/store/${path}`} end>
          {label}
        </NavLink>
      ))}
    </nav>
  );
}
