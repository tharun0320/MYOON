import { beforeEach, describe, expect, it } from 'vitest';
import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { variantlessVariantId } from '@myoon/contracts';
import { createFixtureBackend } from '../../../fixtures';
import { renderApp } from '../../../test/render-app';
import { INVENTORY_CARDS_MEDIA_QUERY } from './InventoryListPage';

describe('InventoryListPage (Task 6)', () => {
  const storeId = 'devfx-indigo-loom';

  beforeEach(() => {
    window.sessionStorage.clear();
  });

  it('renders inventory list with product details, stock count, and stats', async () => {
    await renderApp(`/s/${storeId}/inventory`, { persona: 'owner-multi' });

    expect(await screen.findByRole('heading', { name: /inventory & pricing/i })).toBeInTheDocument();
    expect(screen.getByText('Total variants')).toBeInTheDocument();
    expect(screen.getAllByText(/Low Stock \(≤3\)/i).length).toBeGreaterThan(0);

    // Wait for table rows to load
    expect((await screen.findAllByText('Handloom cotton kurta')).length).toBeGreaterThan(0);
    expect(screen.getAllByText('S • Indigo').length).toBeGreaterThan(0);
  });

  it('filters by low stock status', async () => {
    const user = userEvent.setup();
    await renderApp(`/s/${storeId}/inventory`, { persona: 'owner-multi' });

    await screen.findByRole('heading', { name: /inventory & pricing/i });

    const filterSelect = screen.getByLabelText(/filter by stock status/i);
    await user.selectOptions(filterSelect, 'low_stock');

    await waitFor(() => {
      const badges = screen.getAllByText(/low stock/i);
      expect(badges.length).toBeGreaterThan(0);
    });
  });

  it('searches by keyword', async () => {
    const user = userEvent.setup();
    await renderApp(`/s/${storeId}/inventory`, { persona: 'owner-multi' });

    await screen.findByRole('heading', { name: /inventory & pricing/i });

    const searchInput = screen.getByPlaceholderText(/search product, variant, or sku/i);
    await user.type(searchInput, 'dupatta{enter}');

    await waitFor(() => {
      expect(screen.getAllByText(/Chanderi dupatta/i).length).toBeGreaterThan(0);
      expect(screen.queryByText(/Handloom cotton kurta/i)).not.toBeInTheDocument();
    });
  });

  it('shows staff can adjust stock with reason, but cannot edit price or toggle active', async () => {
    await renderApp(`/s/${storeId}/inventory`, { persona: 'staff-single' });

    expect(await screen.findByRole('heading', { name: /inventory & pricing/i })).toBeInTheDocument();

    // Staff sees notice
    expect(screen.getByText(/staff access/i)).toBeInTheDocument();

    // Staff sees "Adjust stock" buttons after data loads
    const adjustButtons = await screen.findAllByRole('button', { name: /adjust stock/i });
    expect(adjustButtons.length).toBeGreaterThan(0);

    // Staff cannot edit price (all edit price buttons are disabled)
    const editPriceButtons = screen.queryAllByRole('button', { name: /edit price/i });
    expect(editPriceButtons.length).toBeGreaterThan(0);
    for (const btn of editPriceButtons) {
      expect(btn).toBeDisabled();
    }

    // Staff availability switches are disabled
    const switches = screen.getAllByRole('switch');
    for (const sw of switches) {
      expect(sw).toBeDisabled();
    }
  });

  it('renders read-only mode for suspended store', async () => {
    const suspendedStoreId = 'devfx-mira-handloom';
    await renderApp(`/s/${suspendedStoreId}/inventory`, { persona: 'owner-multi' });

    expect(await screen.findByRole('heading', { name: /inventory & pricing/i })).toBeInTheDocument();
    expect(screen.getByText(/store suspended/i)).toBeInTheDocument();

    // Wait for items to load and verify buttons are disabled
    const adjustButtons = await screen.findAllByRole('button', { name: /adjust stock/i });
    for (const btn of adjustButtons) {
      expect(btn).toBeDisabled();
    }

    const editPriceButtons = screen.queryAllByRole('button', { name: /edit price/i });
    for (const btn of editPriceButtons) {
      expect(btn).toBeDisabled();
    }
  });

  it('opens stock adjustment modal', async () => {
    const user = userEvent.setup();
    await renderApp(`/s/${storeId}/inventory`, { persona: 'owner-multi' });

    expect(await screen.findByRole('heading', { name: /inventory & pricing/i })).toBeInTheDocument();

    const adjustButtons = await screen.findAllByRole('button', { name: /adjust stock/i });
    expect(adjustButtons.length).toBeGreaterThan(0);
    const firstAdjust = adjustButtons[0];
    expect(firstAdjust).toBeDefined();
    if (firstAdjust) {
      await user.click(firstAdjust);
    }

    expect(await screen.findByRole('dialog', { name: /update stock/i })).toBeInTheDocument();
  });

  it('opens price edit modal for owner', async () => {
    const user = userEvent.setup();
    await renderApp(`/s/${storeId}/inventory`, { persona: 'owner-multi' });

    expect(await screen.findByRole('heading', { name: /inventory & pricing/i })).toBeInTheDocument();

    const priceButtons = await screen.findAllByRole('button', { name: /edit price/i });
    expect(priceButtons.length).toBeGreaterThan(0);
    const firstPrice = priceButtons[0];
    expect(firstPrice).toBeDefined();
    if (firstPrice) {
      await user.click(firstPrice);
    }

    expect(await screen.findByRole('dialog', { name: /edit price/i })).toBeInTheDocument();
  });

  it('D1: a held price change shows as pending while the effective price stays', async () => {
    const { repositories } = createFixtureBackend({ latencyMs: 0 });
    await repositories.fixtureControls?.startSession('owner-multi');
    const page = await repositories.inventory.list(storeId, { search: 'Chanderi', status: 'all', sort: 'product_asc', page: 1, pageSize: 20 });
    const item = page.items[0];
    if (item === undefined) throw new Error('missing Chanderi dupatta');
    await repositories.inventory.setPrice({
      storeId,
      productId: item.productId,
      offerId: item.offerId,
      expectedRevision: item.revision,
      pricePaise: 389700,
      originalPricePaise: null,
      requestId: '00000000-0000-4000-8000-0000000000a1',
    });

    await renderApp(`/s/${storeId}/inventory?q=Chanderi`, { repositories });
    expect(await screen.findByText('Price change pending review')).toBeInTheDocument();
    expect(screen.getByText('Requested ₹3,897.00')).toBeInTheDocument();
    expect(screen.getByText('₹1,299.00')).toBeInTheDocument();
  });

  it('D2 and D8: a draft cannot be listed, says why, and shows a missing price as Price not set', async () => {
    await renderApp(`/s/${storeId}/inventory?q=Cotton%20lounge`, { persona: 'owner-multi' });
    const toggle = await screen.findByRole('switch', { name: /cotton lounge set/i });
    expect(toggle).toBeDisabled();
    expect(toggle).toHaveAccessibleDescription(/only approved products can be listed/i);
    expect(screen.getByText('Price not set')).toBeInTheDocument();
    expect(screen.queryByText('₹0.00')).not.toBeInTheDocument();
  });

  it('D2: products cannot be listed in a store that is still pending approval', async () => {
    await renderApp('/s/devfx-sutra-lane/inventory', { persona: 'owner-multi' });
    const switches = await screen.findAllByRole('switch');
    const unlisted = switches.filter((toggle) => toggle.getAttribute('aria-checked') === 'false');
    expect(unlisted.length).toBeGreaterThan(0);
    for (const toggle of unlisted) {
      expect(toggle).toBeDisabled();
      expect(toggle).toHaveAccessibleDescription(/after MYOON approves the store/i);
    }
  });

  it('D12: a page past the end offers a way back, and an oversized page size is clamped', async () => {
    const user = userEvent.setup();
    await renderApp(`/s/${storeId}/inventory?page=99&pageSize=500`, { persona: 'owner-multi' });
    expect(await screen.findByText('This page is empty')).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: 'Go to page 1' }));
    expect((await screen.findAllByText('Handloom cotton kurta')).length).toBeGreaterThan(0);
  });

  it('D7: after a conflict the dialog shows the reloaded figures and the retry succeeds', async () => {
    const user = userEvent.setup();
    const { repositories } = await renderApp(`/s/${storeId}/inventory?q=Chanderi`, { persona: 'owner-multi' });
    await user.click(await screen.findByRole('button', { name: 'Adjust stock' }));
    const dialog = screen.getByRole('dialog', { name: /update stock/i });

    // Someone else changes the same product while the dialog is open.
    const query = { search: 'Chanderi', status: 'all', sort: 'product_asc', page: 1, pageSize: 20 } as const;
    const before = (await repositories.inventory.list(storeId, query)).items[0];
    if (before === undefined) throw new Error('missing row');
    await repositories.inventory.setStock({
      storeId,
      productId: before.productId,
      variantId: variantlessVariantId('devfx-chanderi-dupatta'),
      expectedRevision: before.revision,
      stockQuantity: 5,
      requestId: '00000000-0000-4000-8000-0000000000b1',
    });

    const input = within(dialog).getByLabelText(/new stock count/i);
    await user.clear(input);
    await user.type(input, '8');
    await user.click(within(dialog).getByRole('button', { name: 'Save stock' }));
    expect(await within(dialog).findByText(/the latest count is now shown/i)).toBeInTheDocument();
    await waitFor(() => {
      expect(within(dialog).getByText(/current stock:/i)).toHaveTextContent('Current stock: 5');
    });

    await user.click(within(dialog).getByRole('button', { name: 'Save stock' }));
    await waitFor(() => {
      expect(screen.queryByRole('dialog')).not.toBeInTheDocument();
    });
    const after = (await repositories.inventory.list(storeId, query)).items[0];
    expect(after?.stockQuantity).toBe(8);
  });

  it('D13: closing a dialog returns focus to the button that opened it', async () => {
    const user = userEvent.setup();
    await renderApp(`/s/${storeId}/inventory?q=Chanderi`, { persona: 'owner-multi' });
    const opener = await screen.findByRole('button', { name: 'Edit price' });
    await user.click(opener);
    expect(screen.getByRole('dialog', { name: /edit price/i })).toBeInTheDocument();
    await user.keyboard('{Escape}');
    expect(screen.queryByRole('dialog')).not.toBeInTheDocument();
    expect(opener).toHaveFocus();
  });

  it('D13: listing switches name the product and option', async () => {
    await renderApp(`/s/${storeId}/inventory?q=Handloom%20cotton%20kurta`, { persona: 'owner-multi' });
    expect(await screen.findByRole('switch', { name: 'Listed for sale: Handloom cotton kurta, S • Indigo' })).toBeInTheDocument();
  });

  it('D9: product edits and the data-state switch also refresh inventory', async () => {
    const user = userEvent.setup();
    const { router, queryClient } = await renderApp(`/s/${storeId}/inventory`, { persona: 'owner-multi' });
    expect((await screen.findAllByText('Handloom cotton kurta')).length).toBeGreaterThan(0);

    await user.selectOptions(screen.getByLabelText('Data state'), 'error');
    expect(await screen.findByRole('button', { name: 'Try again' })).toBeInTheDocument();
    await user.selectOptions(screen.getByLabelText('Data state'), 'ready');
    expect((await screen.findAllByText('Handloom cotton kurta')).length).toBeGreaterThan(0);

    await router.navigate(`/s/${storeId}/products/devfx-ajrakh-wrap-skirt/edit`);
    await screen.findByLabelText('Product name');
    const inventoryQueries = () => queryClient.getQueryCache().findAll({ queryKey: ['inventory'] });
    expect(inventoryQueries().length).toBeGreaterThan(0);
    for (const cached of inventoryQueries()) expect(cached.state.isInvalidated).toBe(false);
    await user.click(screen.getByRole('button', { name: 'Save draft' }));
    await screen.findByText('Draft saved.');
    for (const cached of inventoryQueries()) expect(cached.state.isInvalidated).toBe(true);
  });

  it('keeps store switching isolated without flashing previous store rows even with async latency', async () => {
    const user = userEvent.setup();
    const { repositories } = createFixtureBackend({ latencyMs: 25 });
    await repositories.fixtureControls?.startSession('owner-multi');
    const { router } = await renderApp(`/s/${storeId}/inventory`, { repositories });
    expect((await screen.findAllByText('Handloom cotton kurta')).length).toBeGreaterThan(0);

    await user.click(screen.getByRole('button', { name: /Switch store/i }));
    await user.click(screen.getByRole('link', { name: /Kora Threads/i }));
    await waitFor(() => {
      const invLinks = screen.getAllByRole('link', { name: 'Inventory' });
      expect(invLinks[0]).toHaveAttribute('href', '/s/devfx-kora-threads/inventory');
    });
    const invLinks = screen.getAllByRole('link', { name: 'Inventory' });
    await user.click(invLinks[0] as HTMLElement);
    await waitFor(() => {
      expect(router.state.location.pathname).toBe('/s/devfx-kora-threads/inventory');
    });
    expect(screen.queryByText('Handloom cotton kurta')).not.toBeInTheDocument();
    expect((await screen.findAllByText('Silk-blend stole')).length).toBeGreaterThan(0);
    expect(screen.queryByText('Handloom cotton kurta')).not.toBeInTheDocument();
  });

  it('isolates multi-variant stock updates, collapses groups, filters by category, and opens History modal', async () => {
    const user = userEvent.setup();
    await renderApp(`/s/${storeId}/inventory?q=Handloom%20cotton%20kurta`, { persona: 'owner-multi' });
    expect(await screen.findByText('S • Indigo')).toBeInTheDocument();
    expect(screen.getByText('M • Indigo')).toBeInTheDocument();
    expect(screen.getByText('L • Indigo')).toBeInTheDocument();

    const adjustBtns = screen.getAllByRole('button', { name: 'Adjust stock' });
    await user.click(adjustBtns[0] as HTMLElement);
    const stockDialog = await screen.findByRole('dialog', { name: /Update Stock/i });
    const qtyInput = within(stockDialog).getByLabelText(/New stock count/i);
    await user.clear(qtyInput);
    await user.type(qtyInput, '12');
    await user.click(within(stockDialog).getByRole('button', { name: 'Save stock' }));
    await waitFor(() => {
      expect(screen.queryByRole('dialog')).not.toBeInTheDocument();
    });

    expect(within(screen.getByText('S • Indigo').closest('tr') as HTMLElement).getByText('6')).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: 'View stock history for Handloom cotton kurta, L • Indigo' }));
    const historyDialog = await screen.findByRole('dialog', { name: /Stock Adjustment History/i });
    expect(within(historyDialog).getByText(/0 → 12/)).toBeInTheDocument();
    await user.click(within(historyDialog).getByRole('button', { name: 'Done' }));

    await user.click(screen.getByRole('button', { name: /Collapse 3 options/i }));
    expect(screen.getByText('3 options collapsed')).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: /Expand 3 options/i }));
    expect(screen.getByText('M • Indigo')).toBeInTheDocument();

    await user.click(screen.getByRole('button', { name: 'Reset filters' }));
    await waitFor(() => {
      expect(screen.getByLabelText('Category')).toBeEnabled();
    });
    await user.selectOptions(screen.getByLabelText('Category'), 'devfx-dupattas');
    expect((await screen.findAllByText('Chanderi dupatta')).length).toBeGreaterThan(0);
    expect(screen.queryByText('Handloom cotton kurta')).not.toBeInTheDocument();
  });

  it('switches to compact card layout at <= 1200px while keeping fallback thumbnails and actions accessible', async () => {
    const originalDescriptor = Object.getOwnPropertyDescriptor(window, 'matchMedia');
    Object.defineProperty(window, 'matchMedia', {
      configurable: true,
      writable: true,
      value: (query: string) => ({
        matches: query === INVENTORY_CARDS_MEDIA_QUERY,
        media: query,
        onchange: null,
        addListener: () => undefined,
        removeListener: () => undefined,
        addEventListener: () => undefined,
        removeEventListener: () => undefined,
        dispatchEvent: () => false,
      }),
    });

    try {
      await renderApp(`/s/${storeId}/inventory`, { persona: 'owner-multi' });
      expect(await screen.findByRole('list', { name: 'Inventory items' })).toBeInTheDocument();
      expect(screen.queryByRole('table')).not.toBeInTheDocument();
      expect(screen.getAllByRole('img', { name: /Ajrakh wrap skirt/i }).length).toBeGreaterThan(0);
      expect(screen.getByRole('img', { name: /No photo for Cotton lounge set/i })).toBeInTheDocument();
      expect(screen.getAllByRole('button', { name: 'Adjust stock' }).length).toBeGreaterThan(0);
      expect(document.querySelectorAll('.inv .prd-tag').length).toBe(0);
    } finally {
      if (originalDescriptor !== undefined) {
        Object.defineProperty(window, 'matchMedia', originalDescriptor);
      } else {
        Reflect.deleteProperty(window, 'matchMedia');
      }
    }
  });

  it('uses plain dot-and-text product review indicators with no pill badges', async () => {
    await renderApp(`/s/${storeId}/inventory`, { persona: 'owner-multi' });
    expect((await screen.findAllByText('Handloom cotton kurta')).length).toBeGreaterThan(0);
    expect(document.querySelectorAll('.inv .prd-tag').length).toBe(0);
    expect(screen.getAllByText('Draft').length).toBeGreaterThan(0);
    expect(screen.getAllByText('Changes requested').length).toBeGreaterThan(0);
    expect(screen.getAllByText('Approved').length).toBeGreaterThan(0);
    expect(screen.getAllByText('In review').length).toBeGreaterThan(0);
  });
});
