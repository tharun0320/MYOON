import { beforeEach, describe, expect, it, vi } from 'vitest';
import { render, screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { QueryClientProvider } from '@tanstack/react-query';
import {
  OfferIdSchema,
  paise,
  ProductIdSchema,
  RequestIdSchema,
  StoreIdSchema,
  UserIdSchema,
  VariantIdSchema,
  type SellerInventoryItem,
} from '@myoon/contracts';
import { createQueryClient } from '../../../app/query-client';
import { RepositoriesContext } from '../../../app/repositories';
import { ActiveStoreContext, createActiveStore } from '../../stores/active-store';
import { createFixtureRepositories } from '../../../fixtures';
import { PriceModal } from './PriceModal';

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
  pricePaise: paise(189900), // ₹1,899
  originalPricePaise: paise(229900), // ₹2,299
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
          <PriceModal item={item} onClose={onClose} />
        </QueryClientProvider>
      </ActiveStoreContext>
    </RepositoriesContext>,
  );
  return { ...utils, repositories, onClose };
}

describe('PriceModal (Task 5)', () => {
  beforeEach(() => {
    window.sessionStorage.clear();
  });

  it('renders current price in rupees and parses inputs with plain offer-scope note', async () => {
    await renderModal();
    expect(screen.getByRole('dialog', { name: /edit price/i })).toBeInTheDocument();
    expect(screen.getByLabelText(/selling price/i)).toHaveValue('1899');
    expect(screen.getByLabelText(/original price/i)).toHaveValue('2299');
    expect(
      screen.getByText('This price applies to all sizes and colors under this product offer.'),
    ).toBeInTheDocument();
    expect(screen.queryByText(/pricing authority/i)).not.toBeInTheDocument();
  });

  it('validates original price must be higher than selling price', async () => {
    const user = userEvent.setup();
    await renderModal();

    const sellingInput = screen.getByLabelText(/selling price/i);
    const originalInput = screen.getByLabelText(/original price/i);

    // Set original lower than selling
    await user.clear(sellingInput);
    await user.type(sellingInput, '2500');
    await user.clear(originalInput);
    await user.type(originalInput, '2000');

    const reviewBtn = screen.getByRole('button', { name: /review price change/i });
    await user.click(reviewBtn);

    expect(screen.getByText(/original price must be higher than the selling price/i)).toBeInTheDocument();
  });

  it('shows comparison diff and confirmation step before applying', async () => {
    const user = userEvent.setup();
    const onClose = vi.fn();
    await renderModal(sampleItem, onClose);

    const sellingInput = screen.getByLabelText(/selling price/i);
    await user.clear(sellingInput);
    await user.type(sellingInput, '1999');

    // Step 1: Review
    const reviewBtn = screen.getByRole('button', { name: /review price change/i });
    await user.click(reviewBtn);

    // Displays comparison confirmation
    expect(screen.getByText(/confirm price update/i)).toBeInTheDocument();
    expect(screen.getByText(/₹1,899/)).toBeInTheDocument(); // existing
    expect(screen.getByText(/₹1,999/)).toBeInTheDocument(); // proposed

    // Step 2: Confirm
    const confirmBtn = screen.getByRole('button', { name: /confirm & apply/i });
    await user.click(confirmBtn);

    await waitFor(() => {
      expect(onClose).toHaveBeenCalled();
    });
  });

  it('D1: a change held for review keeps the effective price and says the change is pending', async () => {
    const user = userEvent.setup();
    const onClose = vi.fn();
    const { repositories } = await renderModal(sampleItem, onClose);

    const sellingInput = screen.getByLabelText(/selling price/i);
    await user.clear(screen.getByLabelText(/original price/i));
    await user.clear(sellingInput);
    await user.type(sellingInput, '3500');
    await user.click(screen.getByRole('button', { name: /review price change/i }));
    // The browser does not predict the outcome; there is no threshold in the client.
    expect(screen.queryByText(/requires myoon review/i)).not.toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: /confirm & apply/i }));

    expect(await screen.findByRole('heading', { name: /price change pending review/i })).toBeInTheDocument();
    expect(screen.getByRole('status')).toHaveTextContent(/customers still pay ₹1,899.00/i);
    expect(screen.getByRole('status')).toHaveTextContent(/₹3,500.00 goes live only if MYOON approves it/i);
    expect(onClose).not.toHaveBeenCalled();

    const page = await repositories.inventory.list('devfx-indigo-loom', {
      search: 'Handloom cotton kurta',
      status: 'all',
      sort: 'product_asc',
      page: 1,
      pageSize: 50,
    });
    const row = page.items.find((i) => i.variantId === sampleItem.variantId);
    expect(row?.pricePaise).toBe(189900);
    expect(row?.pendingPrice?.pricePaise).toBe(350000);

    await user.click(screen.getByRole('button', { name: /done/i }));
    expect(onClose).toHaveBeenCalled();
  });

  it('D1: shows an existing pending change and that a new price replaces it', async () => {
    await renderModal({
      ...sampleItem,
      pendingPrice: {
        requestId: RequestIdSchema.parse('99999999-9999-4999-8999-999999999999'),
        pricePaise: paise(400000),
        originalPricePaise: null,
        requestedAt: new Date().toISOString(),
        requestedBy: UserIdSchema.parse('00000000-0000-4000-8000-00000000f001'),
      },
    });
    expect(screen.getByText(/price change pending review:/i)).toBeInTheDocument();
    expect(screen.getByText(/₹4,000.00 is waiting for MYOON/i)).toBeInTheDocument();
    expect(screen.getByText(/sending a new price replaces that request/i)).toBeInTheDocument();
  });

  it('D8: a product with no price starts empty and shows Not set, never ₹0.00', async () => {
    const user = userEvent.setup();
    await renderModal({ ...sampleItem, pricePaise: null, originalPricePaise: null });
    expect(screen.getByLabelText(/selling price/i)).toHaveValue('');
    await user.type(screen.getByLabelText(/selling price/i), '999');
    await user.click(screen.getByRole('button', { name: /review price change/i }));
    expect(screen.getByText('Not set')).toBeInTheDocument();
    expect(screen.queryByText(/₹0.00/)).not.toBeInTheDocument();
  });

  it('D13: Escape closes the dialog', async () => {
    const user = userEvent.setup();
    const onClose = vi.fn();
    await renderModal(sampleItem, onClose);
    await user.keyboard('{Escape}');
    expect(onClose).toHaveBeenCalled();
  });

  it('displays conflict error when price was modified concurrently', async () => {
    const user = userEvent.setup();
    const onClose = vi.fn();
    // Pass stale revision 1
    await renderModal({ ...sampleItem, revision: 1 }, onClose);

    const sellingInput = screen.getByLabelText(/selling price/i);
    await user.clear(sellingInput);
    await user.type(sellingInput, '2099');

    await user.click(screen.getByRole('button', { name: /review price change/i }));
    await user.click(screen.getByRole('button', { name: /confirm & apply/i }));

    expect(
      await screen.findByText(/this offer was changed somewhere else/i),
    ).toBeInTheDocument();
    expect(onClose).not.toHaveBeenCalled();
  });

  it('shows live current vs proposed price and discount percentage preview while typing', async () => {
    const user = userEvent.setup();
    await renderModal();

    const preview = screen.getByLabelText('Current and proposed price summary');
    expect(preview).toHaveTextContent('₹1,899.00');
    expect(preview).toHaveTextContent('-17%');

    const sellingInput = screen.getByLabelText(/selling price/i);
    await user.clear(sellingInput);
    await user.type(sellingInput, '1500');
    const originalInput = screen.getByLabelText(/original price/i);
    await user.clear(originalInput);
    await user.type(originalInput, '2500');

    expect(preview).toHaveTextContent('₹1,500.00');
    expect(preview).toHaveTextContent('-40% off');
  });
});
