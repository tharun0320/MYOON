import { beforeEach, describe, expect, it, vi } from 'vitest';
import { render, screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { QueryClientProvider } from '@tanstack/react-query';
import {
  OfferIdSchema,
  paise,
  ProductIdSchema,
  StoreIdSchema,
  UserIdSchema,
  VariantIdSchema,
  type SellerInventoryItem,
} from '@myoon/contracts';
import { createQueryClient } from '../../../app/query-client';
import { RepositoriesContext } from '../../../app/repositories';
import { ActiveStoreContext, createActiveStore } from '../../stores/active-store';
import { createFixtureRepositories } from '../../../fixtures';
import { StockModal } from './StockModal';

const sampleItem: SellerInventoryItem = {
  productId: ProductIdSchema.parse('devfx-handloom-cotton-kurta'),
  offerId: OfferIdSchema.parse('devfx-handloom-cotton-kurta-offer'),
  storeId: StoreIdSchema.parse('devfx-indigo-loom'),
  variantId: VariantIdSchema.parse('devfx-handloom-cotton-kurta-v1'),
  productName: 'Handloom cotton kurta',
  thumbnail: null,
  sizeLabel: 'S',
  colorName: 'Indigo',
  sku: 'HCK-IND-S',
  stockQuantity: 6,
  pricePaise: paise(189900),
  originalPricePaise: paise(229900),
  isListed: true,
  moderationStatus: 'approved',
  revision: 3,
  updatedAt: new Date().toISOString(),
  stockStatus: 'in_stock',
  pendingPrice: null,
};

async function renderModal(item: SellerInventoryItem = sampleItem, onClose = vi.fn()) {
  const queryClient = createQueryClient();
  const repositories = createFixtureRepositories({ latencyMs: 0 });
  await repositories.fixtureControls?.startSession('owner-multi');
  const session = {
    userId: UserIdSchema.parse('00000000-0000-4000-8000-00000000f001'),
    displayLabel: 'owner@fixture.invalid',
    kind: 'fixture' as const,
  };
  const membership = {
    storeId: StoreIdSchema.parse('devfx-indigo-loom'),
    storeName: 'Indigo Loom Studio',
    storeStatus: 'approved' as const,
    role: 'owner' as const,
    isActive: true,
    joinedAt: new Date().toISOString(),
  };
  const activeStore = createActiveStore(
    session,
    {
      userId: session.userId,
      memberships: [membership],
      application: null,
    },
    membership,
  );

  const utils = render(
    <RepositoriesContext value={repositories}>
      <ActiveStoreContext value={activeStore}>
        <QueryClientProvider client={queryClient}>
          <StockModal item={item} onClose={onClose} />
        </QueryClientProvider>
      </ActiveStoreContext>
    </RepositoriesContext>,
  );
  return { ...utils, repositories, onClose };
}

describe('StockModal (Task 4)', () => {
  beforeEach(() => {
    window.sessionStorage.clear();
  });

  it('renders modal dialog with item details and current stock', async () => {
    await renderModal();
    expect(screen.getByRole('dialog', { name: /update stock/i })).toBeInTheDocument();
    expect(screen.getByText('Handloom cotton kurta')).toBeInTheDocument();
    expect(screen.getByText(/S • Indigo/i)).toBeInTheDocument();
    expect(screen.getByText('6')).toBeInTheDocument(); // current stock
  });

  it('validates negative stock input on set mode', async () => {
    const user = userEvent.setup();
    await renderModal();

    const input = screen.getByLabelText(/new stock count/i);
    await user.clear(input);
    await user.type(input, '-5');

    const submitBtn = screen.getByRole('button', { name: /save stock/i });
    await user.click(submitBtn);

    expect(screen.getByText(/stock cannot be negative/i)).toBeInTheDocument();
  });

  it('validates adjustment reason is mandatory on adjust mode when custom reason is selected', async () => {
    const user = userEvent.setup();
    await renderModal();

    // Switch to adjust tab
    await user.click(screen.getByRole('tab', { name: /adjust by amount/i }));

    const deltaInput = screen.getByLabelText(/change in stock/i);
    await user.type(deltaInput, '2');

    // Select 'Other' to trigger custom reason requirement
    const reasonSelect = screen.getByLabelText(/reason for adjustment/i);
    await user.selectOptions(reasonSelect, 'Other');

    // Submit with empty specific reason
    const submitBtn = screen.getByRole('button', { name: /apply adjustment/i });
    await user.click(submitBtn);

    expect(screen.getByText(/adjustment reason is required/i)).toBeInTheDocument();
  });

  it('submits adjustment and displays updated stock', async () => {
    const user = userEvent.setup();
    const onClose = vi.fn();
    await renderModal(sampleItem, onClose);

    await user.click(screen.getByRole('tab', { name: /adjust by amount/i }));

    const deltaInput = screen.getByLabelText(/change in stock/i);
    await user.type(deltaInput, '3');

    // Select reason
    const reasonSelect = screen.getByLabelText(/reason for adjustment/i);
    await user.selectOptions(reasonSelect, 'Restock from workshop');

    const submitBtn = screen.getByRole('button', { name: /apply adjustment/i });
    await user.click(submitBtn);

    // Modal closes on success
    await waitFor(() => {
      expect(onClose).toHaveBeenCalled();
    });
  });

  it('displays conflict warning when revision is stale', async () => {
    const user = userEvent.setup();
    const onClose = vi.fn();
    // Pass stale revision 1 when catalog is on revision 3
    await renderModal({ ...sampleItem, revision: 1 }, onClose);

    const input = screen.getByLabelText(/new stock count/i);
    await user.clear(input);
    await user.type(input, '10');

    const submitBtn = screen.getByRole('button', { name: /save stock/i });
    await user.click(submitBtn);

    expect(
      await screen.findByText(/this stock was changed somewhere else/i),
    ).toBeInTheDocument();
    expect(onClose).not.toHaveBeenCalled();
  });

  it('D4: stock that was never entered cannot be adjusted by amount; an exact count is required first', async () => {
    const user = userEvent.setup();
    await renderModal({ ...sampleItem, stockQuantity: null, stockStatus: 'unentered' });
    const adjustTab = screen.getByRole('tab', { name: /adjust by amount/i });
    expect(adjustTab).toHaveAttribute('aria-disabled', 'true');
    await user.click(adjustTab);
    expect(screen.getByRole('tab', { name: /set exact count/i })).toHaveAttribute('aria-selected', 'true');
    expect(screen.getByLabelText(/new stock count/i)).toHaveValue(null);
    expect(screen.getByText(/record an exact count first/i)).toBeInTheDocument();
    expect(screen.queryByLabelText(/change in stock/i)).not.toBeInTheDocument();
  });

  it('D12: rejects fractional and oversized counts in the browser', async () => {
    const user = userEvent.setup();
    await renderModal();
    const input = screen.getByLabelText(/new stock count/i);
    await user.clear(input);
    await user.type(input, '2.5');
    await user.click(screen.getByRole('button', { name: /save stock/i }));
    expect(screen.getByText(/enter a whole number of units/i)).toBeInTheDocument();
    await user.clear(input);
    await user.type(input, '10000');
    await user.click(screen.getByRole('button', { name: /save stock/i }));
    expect(screen.getByText(/cannot be more than 9999 units/i)).toBeInTheDocument();
  });

  it('D12: rejects a fractional adjustment', async () => {
    const user = userEvent.setup();
    await renderModal();
    await user.click(screen.getByRole('tab', { name: /adjust by amount/i }));
    await user.type(screen.getByLabelText(/change in stock/i), '1.5');
    await user.click(screen.getByRole('button', { name: /apply adjustment/i }));
    expect(screen.getByText(/enter a whole number of units to add/i)).toBeInTheDocument();
  });

  it('D13: tabs are linked to their panel and follow arrow keys', async () => {
    const user = userEvent.setup();
    await renderModal();
    const setTab = screen.getByRole('tab', { name: /set exact count/i });
    const panel = screen.getByRole('tabpanel');
    expect(setTab).toHaveAttribute('aria-controls', panel.id);
    expect(panel).toHaveAttribute('aria-labelledby', setTab.id);
    setTab.focus();
    await user.keyboard('{ArrowRight}');
    const adjustTab = screen.getByRole('tab', { name: /adjust by amount/i });
    expect(adjustTab).toHaveAttribute('aria-selected', 'true');
    expect(adjustTab).toHaveFocus();
  });

  it('D13: keeps keyboard focus inside the dialog and closes on Escape', async () => {
    const user = userEvent.setup();
    const onClose = vi.fn();
    await renderModal(sampleItem, onClose);
    const ledgerButton = screen.getByRole('button', { name: /view adjustment ledger/i });
    ledgerButton.focus();
    await user.tab();
    expect(screen.getByRole('button', { name: 'Close' })).toHaveFocus();
    await user.tab({ shift: true });
    expect(ledgerButton).toHaveFocus();
    await user.keyboard('{Escape}');
    expect(onClose).toHaveBeenCalled();
  });

  it('updates live current stock, adjustment, and resulting stock preview without redundant hint text', async () => {
    const user = userEvent.setup();
    await renderModal();

    await user.click(screen.getByRole('tab', { name: /adjust by amount/i }));
    await user.click(screen.getByRole('button', { name: '+5' }));

    expect(screen.queryByText(/resulting count will be:/i)).not.toBeInTheDocument();
    const reviewBox = screen.getByLabelText('Stock quantity review');
    expect(reviewBox).toHaveTextContent('Current stock6 units');
    expect(reviewBox).toHaveTextContent('Adjustment+5');
    expect(reviewBox).toHaveTextContent('Resulting stock11 unitsIn stock');

    await user.click(screen.getByRole('button', { name: '-5' }));
    expect(reviewBox).toHaveTextContent('Resulting stock1 unitsLow stock');
  });
});
