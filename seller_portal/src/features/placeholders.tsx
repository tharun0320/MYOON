import { FeaturePlaceholder } from './FeaturePlaceholder';

/* Route placeholders for S1B. Each becomes its own feature folder when built. */

export function InventoryPage() {
  return (
    <FeaturePlaceholder
      title="Inventory"
      lede="Stock counts per product and size."
      requires="stock.adjust"
      deniedWhat="inventory"
      planned={[
        'Stock table per variant with low and out-of-stock filters',
        'Set an exact count (checked against the count you last saw) or adjust by a number with a reason',
        'No optimistic updates: the screen shows the server’s answer',
      ]}
      contracts={['seller_stock_set', 'seller_stock_adjust']}
    />
  );
}

export function StoreSettingsPage() {
  return (
    <FeaturePlaceholder
      title="Store settings"
      lede="Profile, opening hours, closures, delivery and tax details."
      requires="store.edit_profile_hours"
      deniedWhat="store settings"
      planned={[
        'Store profile, logo and cover image',
        'Weekly opening hours and one-off closures',
        'Delivery policy and tax profile proposals, reviewed by MYOON',
      ]}
      contracts={['seller_store_get']}
    />
  );
}

export function TeamPage() {
  return (
    <FeaturePlaceholder
      title="Team"
      lede="Who can work in this store and what they can do."
      requires="team.manage"
      deniedWhat="team management"
      planned={['Team list with roles', 'Invite by email with an expiring link', 'Change a role or remove a member', 'Transfer ownership']}
      contracts={['seller_staff_list']}
    />
  );
}
