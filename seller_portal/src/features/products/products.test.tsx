import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { ProductIdSchema, RequestIdSchema, StoreIdSchema } from '@myoon/contracts';
import { createFixtureRepositories } from '../../fixtures';
import { renderApp } from '../../test/render-app';
import { PRODUCT_CARDS_MEDIA_QUERY } from './presentation/ProductListPage';

const LIST = '/s/devfx-indigo-loom/products';

async function openList(persona = 'owner-multi', path = LIST) {
  const result = await renderApp(path, { persona });
  await screen.findByRole('heading', { level: 1, name: 'Products' });
  return result;
}

describe('product list', () => {
  it('shows the first page with status, price, options and stock', async () => {
    await openList();
    expect(await screen.findByText('Showing 1–10 of 24')).toBeInTheDocument();
    const table = screen.getByRole('table', { name: 'Products in this store' });
    expect(within(table).getAllByRole('row')).toHaveLength(11);
    expect(screen.getByRole('link', { name: 'New product' })).toBeInTheDocument();
  });

  it('moves between pages', async () => {
    const user = userEvent.setup();
    const { router } = await openList();
    await screen.findByText('Showing 1–10 of 24');
    await user.click(screen.getByRole('button', { name: 'Next' }));
    expect(await screen.findByText('Showing 11–20 of 24')).toBeInTheDocument();
    expect(router.state.location.search).toBe('?page=2');
    await user.click(screen.getByRole('button', { name: 'Page 3' }));
    expect(await screen.findByText('Showing 21–24 of 24')).toBeInTheDocument();
  });

  it('searches, filters by status and clears filters', async () => {
    const user = userEvent.setup();
    await openList();
    await user.type(screen.getByLabelText('Search products'), 'dupatta');
    await user.click(screen.getByRole('button', { name: 'Search' }));
    expect(await screen.findByText('Showing 1–3 of 3')).toBeInTheDocument();
    await user.selectOptions(screen.getByLabelText('Review status'), 'suspended');
    expect(await screen.findByText('No products match')).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: 'Clear filters' }));
    expect(await screen.findByText('Showing 1–10 of 24')).toBeInTheDocument();
    await user.selectOptions(screen.getByLabelText('Review status'), 'rejected');
    expect(await screen.findByRole('link', { name: 'Bandhani stole' })).toBeInTheDocument();
    expect(screen.getByRole('link', { name: 'Printed tunic' })).toBeInTheDocument();
  });

  it('ignores bad URL values instead of failing', async () => {
    await openList('owner-multi', `${LIST}?status=bogus&pageSize=7&page=-2`);
    expect(await screen.findByText('Showing 1–10 of 24')).toBeInTheDocument();
  });

  it('labels the simulated moderation in fixture mode', async () => {
    await openList();
    expect(screen.getByText(/Review states, reviewer notes and checks on this page are simulated/)).toBeInTheDocument();
  });

  it('shows empty and error states', async () => {
    const empty = await renderApp(LIST, { persona: 'owner-multi', scenario: 'empty' });
    expect(await screen.findByText('No products yet')).toBeInTheDocument();
    empty.unmount();
    await renderApp(LIST, { persona: 'owner-multi', scenario: 'error' });
    expect(await screen.findByText('Could not reach MYOON')).toBeInTheDocument();
  });

  it('keeps each store’s catalog separate when switching store', async () => {
    const user = userEvent.setup();
    const { router } = await openList();
    expect(await screen.findByRole('link', { name: 'Chanderi dupatta' })).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: /Switch store/ }));
    await user.click(screen.getByRole('link', { name: /Kora Threads/ }));
    await waitFor(() => {
      expect(router.state.location.pathname).toBe('/s/devfx-kora-threads');
    });
    await router.navigate('/s/devfx-kora-threads/products');
    expect(await screen.findByRole('link', { name: 'Silk-blend stole' })).toBeInTheDocument();
    expect(screen.queryByRole('link', { name: 'Chanderi dupatta' })).not.toBeInTheDocument();
  });
});

describe('role-aware catalog (presentation hints only)', () => {
  it('gives staff a read-only catalog', async () => {
    await openList('staff-single');
    expect(screen.getByText(/Your role can see products but not change them/)).toBeInTheDocument();
    expect(screen.queryByRole('link', { name: 'New product' })).not.toBeInTheDocument();
  });

  it('shows staff a product without edit actions and blocks the editor', async () => {
    const { router } = await renderApp(`${LIST}/devfx-ajrakh-wrap-skirt`, { persona: 'staff-single' });
    await screen.findByRole('heading', { level: 1, name: 'Ajrakh wrap skirt' });
    expect(screen.queryByRole('link', { name: 'Edit draft' })).not.toBeInTheDocument();
    expect(screen.queryByRole('button', { name: 'Submit for review' })).not.toBeInTheDocument();
    await router.navigate(`${LIST}/devfx-ajrakh-wrap-skirt/edit`);
    await screen.findByRole('heading', { level: 1, name: 'Edit: Ajrakh wrap skirt' });
    expect(screen.getByText('Your role cannot open product editing')).toBeInTheDocument();
    await router.navigate(`${LIST}/new`);
    await screen.findByRole('heading', { level: 1, name: 'New product' });
    expect(screen.getByText('Your role cannot open product editing')).toBeInTheDocument();
  });

  it('pauses editing for a suspended store', async () => {
    const { router } = await openList('owner-multi', '/s/devfx-mira-handloom/products');
    expect(screen.getByText(/Catalog changes are paused/)).toBeInTheDocument();
    expect(screen.queryByRole('link', { name: 'New product' })).not.toBeInTheDocument();
    await router.navigate('/s/devfx-mira-handloom/products/devfx-mira-cotton-dupatta/edit');
    await screen.findByRole('heading', { level: 1, name: 'Edit: Mira cotton dupatta' });
    expect(screen.getByText(/Catalog changes are paused/)).toBeInTheDocument();
    expect(screen.queryByRole('button', { name: 'Save draft' })).not.toBeInTheDocument();
  });

  it('treats another store’s product id as not available', async () => {
    await renderApp(`${LIST}/devfx-silk-blend-stole`, { persona: 'owner-multi' });
    expect(await screen.findByText('This product is not available in this store')).toBeInTheDocument();
  });

  it('keeps MYOON catalog products read-only', async () => {
    await renderApp(`${LIST}/devfx-myoon-basics-cotton-tee`, { persona: 'owner-multi' });
    expect(await screen.findByText('MYOON catalog product.')).toBeInTheDocument();
    expect(screen.queryByRole('link', { name: 'Request changes' })).not.toBeInTheDocument();
  });
});

describe('moderation states on the product page', () => {
  it('shows the reviewer note on a product returned for changes', async () => {
    await renderApp(`${LIST}/devfx-bandhani-stole`, { persona: 'owner-multi' });
    expect(await screen.findByText(/Note from the MYOON review/)).toBeInTheDocument();
    expect(screen.getByText(/The photos show a different colour/)).toBeInTheDocument();
    expect(screen.getByRole('link', { name: 'Edit draft' })).toBeInTheDocument();
  });

  it('locks a product in review', async () => {
    const { router } = await renderApp(`${LIST}/devfx-ikat-midi-dress`, { persona: 'owner-multi' });
    expect(await screen.findByText(/Waiting for MYOON to review/)).toBeInTheDocument();
    expect(screen.queryByRole('link', { name: 'Edit draft' })).not.toBeInTheDocument();
    await router.navigate(`${LIST}/devfx-ikat-midi-dress/edit`);
    await screen.findByRole('heading', { level: 1, name: 'Edit: Ikat midi dress' });
    expect(screen.getByText(/Editing is paused until the review is finished/)).toBeInTheDocument();
    expect(screen.queryByRole('button', { name: 'Save draft' })).not.toBeInTheDocument();
  });

  it('explains a suspended product', async () => {
    await renderApp(`${LIST}/devfx-zari-border-saree`, { persona: 'owner-multi' });
    expect(await screen.findByText(/MYOON has hidden this product from customers/)).toBeInTheDocument();
    expect(screen.getByText(/zari work differs from the photos/)).toBeInTheDocument();
  });

  it('never presents a seller-entered HSN code as verified', async () => {
    await renderApp(`${LIST}/devfx-chikankari-kurta`, { persona: 'owner-multi' });
    expect(await screen.findByText('Not verified yet')).toBeInTheDocument();
  });

  it('shows a pending change request and lets the owner withdraw it', async () => {
    const user = userEvent.setup();
    await renderApp(`${LIST}/devfx-linen-coord-set`, { persona: 'owner-multi' });
    expect(await screen.findByText('Change request in review')).toBeInTheDocument();
    expect(screen.queryByRole('link', { name: 'Request changes' })).not.toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: 'Withdraw change request' }));
    expect(await screen.findByRole('link', { name: 'Request changes' })).toBeInTheDocument();
  });
});

describe('product editor', () => {
  it('requires a name to save a draft and summarises errors', async () => {
    const user = userEvent.setup();
    await renderApp(`${LIST}/new`, { persona: 'owner-multi' });
    await user.click(await screen.findByRole('button', { name: 'Save draft' }));
    const summary = await screen.findByRole('alert');
    expect(summary).toHaveTextContent('Fix 1 thing before continuing');
    expect(summary).toHaveTextContent('Product name: Enter a product name');
  });

  it('lists everything missing when submitting too early', async () => {
    const user = userEvent.setup();
    await renderApp(`${LIST}/new`, { persona: 'owner-multi' });
    await user.type(await screen.findByLabelText('Product name'), 'Half-done kurta');
    await user.click(screen.getByRole('button', { name: 'Submit for review' }));
    const summary = await screen.findByRole('alert');
    for (const text of ['Add a description', 'Choose a category', 'Add at least one image', 'Enter the HSN code', 'Enter a price', 'Add at least one size or colour']) {
      expect(summary).toHaveTextContent(text);
    }
  });

  it('validates money, HSN, SKU and stock formats', async () => {
    const user = userEvent.setup();
    await renderApp(`${LIST}/new`, { persona: 'owner-multi' });
    await user.type(await screen.findByLabelText('Product name'), 'Format test');
    await user.type(screen.getByLabelText('Selling price (₹)'), '12.345');
    await user.type(screen.getByLabelText('HSN code'), '62A');
    await user.click(screen.getByRole('button', { name: 'Add a size or colour' }));
    await user.type(screen.getByLabelText('Size'), 'M');
    await user.type(screen.getByLabelText('SKU'), 'bad sku!');
    await user.type(screen.getByLabelText('Stock'), '1.5');
    await user.click(screen.getByRole('button', { name: 'Save draft' }));
    const summary = await screen.findByRole('alert');
    expect(summary).toHaveTextContent('Enter an amount like 1899 or 1899.50');
    expect(summary).toHaveTextContent('HSN code must be 4 to 8 digits');
    expect(summary).toHaveTextContent('Option 1 SKU');
    expect(summary).toHaveTextContent('Option 1 stock');
  });

  it('flags a discount price that is not higher than the price, and duplicate sizes', async () => {
    const user = userEvent.setup();
    await renderApp(`${LIST}/new`, { persona: 'owner-multi' });
    await user.type(await screen.findByLabelText('Product name'), 'Dup test');
    await user.type(screen.getByLabelText('Selling price (₹)'), '1000');
    await user.type(screen.getByLabelText(/Price before discount/), '900');
    await user.click(screen.getByRole('button', { name: 'M' }));
    await user.click(screen.getByRole('button', { name: 'Add sizes' }));
    await user.click(screen.getByRole('button', { name: 'Add a size or colour' }));
    const sizes = screen.getAllByLabelText('Size');
    await user.type(sizes[1] as HTMLElement, 'm');
    await user.click(screen.getByRole('button', { name: 'Save draft' }));
    const summary = await screen.findByRole('alert');
    expect(summary).toHaveTextContent('must be higher than the selling price');
    expect(summary).toHaveTextContent('This size and colour is already listed');
  });

  it('saves a draft edit and shows it everywhere', async () => {
    const user = userEvent.setup();
    const { router } = await renderApp(`${LIST}/devfx-ajrakh-wrap-skirt/edit`, { persona: 'owner-multi' });
    const name = await screen.findByLabelText('Product name');
    await waitFor(() => {
      expect(screen.getByLabelText('Category')).toHaveValue('devfx-bottoms');
    });
    await user.clear(name);
    await user.type(name, 'Ajrakh wrap skirt, long');
    await user.click(screen.getByRole('button', { name: 'Save draft' }));
    expect(await screen.findByText('Draft saved.')).toBeInTheDocument();
    expect(screen.getByRole('heading', { level: 1, name: 'Ajrakh wrap skirt, long' })).toBeInTheDocument();
    await router.navigate(LIST);
    expect(await screen.findByRole('link', { name: 'Ajrakh wrap skirt, long' })).toBeInTheDocument();
  });

  it('creates a complete product and submits it for review', async () => {
    const user = userEvent.setup();
    await renderApp(`${LIST}/new`, { persona: 'owner-multi' });
    await user.type(await screen.findByLabelText('Product name'), 'Synthetic linen stole');
    await waitFor(() => {
      expect(screen.getByLabelText('Category')).toBeEnabled();
    });
    await user.selectOptions(screen.getByLabelText('Category'), 'devfx-stoles');
    await user.type(screen.getByLabelText('Description'), 'A synthetic stole used by the test suite.');
    await user.click(screen.getByRole('button', { name: 'Add photo placeholder' }));
    await user.type(screen.getByLabelText('Selling price (₹)'), '1,499.50');
    await user.click(screen.getByLabelText('One option only'));
    await user.type(screen.getByLabelText(/^SKU/), 'SLS-01');
    await user.type(screen.getByLabelText('Stock quantity'), '7');
    await user.type(screen.getByLabelText('HSN code'), '6214');
    await user.click(screen.getByRole('button', { name: 'Submit for review' }));
    expect(await screen.findByText('Submitted for review.')).toBeInTheDocument();
    expect(screen.getByRole('heading', { level: 1, name: 'Synthetic linen stole' })).toBeInTheDocument();
    expect(screen.getAllByText('In review').length).toBeGreaterThan(0);
    expect(screen.getByText('₹1,499.50')).toBeInTheDocument();
    expect(screen.getByText('Not verified yet')).toBeInTheDocument();
  });

  it('sends edits to an approved product as a change request with price locked', async () => {
    const user = userEvent.setup();
    await renderApp(`${LIST}/devfx-chanderi-dupatta/edit`, { persona: 'owner-multi' });
    expect(await screen.findByRole('heading', { level: 1, name: 'Request changes: Chanderi dupatta' })).toBeInTheDocument();
    expect(screen.getByLabelText('Selling price (₹)')).toHaveAttribute('readonly');
    expect(screen.getByLabelText('Stock quantity')).toHaveAttribute('readonly');
    await user.click(screen.getByRole('button', { name: 'Send change request' }));
    expect(await screen.findByRole('alert')).toHaveTextContent('Nothing customers see has changed yet.');
    const name = screen.getByLabelText('Product name');
    await user.clear(name);
    await user.type(name, 'Chanderi dupatta, gold border');
    await user.click(screen.getByRole('button', { name: 'Send change request' }));
    expect(await screen.findByText(/Change request sent/)).toBeInTheDocument();
    expect(screen.getByRole('heading', { level: 1, name: 'Chanderi dupatta' })).toBeInTheDocument();
    expect(screen.getByText('Change request in review')).toBeInTheDocument();
  });

  it('reports a conflicting edit and reloads the latest version', async () => {
    const user = userEvent.setup();
    const { repositories } = await renderApp(`${LIST}/devfx-chikankari-kurta/edit`, { persona: 'owner-multi' });
    await screen.findByLabelText('Product name');
    const storeId = StoreIdSchema.parse('devfx-indigo-loom');
    const productId = ProductIdSchema.parse('devfx-chikankari-kurta');
    const current = await repositories.products.get(storeId, productId);
    await repositories.products.updateDraft(storeId, productId, current.revision, {
      requestId: RequestIdSchema.parse(crypto.randomUUID()),
      content: { ...current.content, name: 'Changed in another tab' },
      offer: current.offer,
    });
    await user.click(screen.getByRole('button', { name: 'Save draft' }));
    expect(await screen.findByText(/This product was changed somewhere else/)).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: 'Load the latest version' }));
    await waitFor(() => {
      expect(screen.getByLabelText('Product name')).toHaveValue('Changed in another tab');
    });
  });

  it('builds variant rows quickly for one colour', async () => {
    const user = userEvent.setup();
    await renderApp(`${LIST}/new`, { persona: 'owner-multi' });
    await user.type(await screen.findByLabelText('Colour for the sizes'), 'Indigo');
    for (const size of ['S', 'M', 'L']) await user.click(screen.getByRole('button', { name: size }));
    await user.click(screen.getByRole('button', { name: 'Add sizes' }));
    expect(screen.getAllByLabelText('Size').map((input) => (input as HTMLInputElement).value)).toEqual(['S', 'M', 'L']);
    expect(screen.getAllByLabelText('Colour').map((input) => (input as HTMLInputElement).value)).toEqual(['Indigo', 'Indigo', 'Indigo']);
  });

  it('validates local preview images, promotes main cover, and builds multi-colour variant matrices', async () => {
    const user = userEvent.setup({ applyAccept: false });
    await renderApp(`${LIST}/new`, { persona: 'owner-multi' });
    const fileInput = await screen.findByLabelText('Choose preview photos');

    const badFile = new File(['hello'], 'notes.txt', { type: 'text/plain' });
    await user.upload(fileInput, badFile);
    expect(await screen.findByText(/is not a JPEG, PNG, or WebP image/)).toBeInTheDocument();

    const firstImg = new File(['img-1'], 'front-view.png', { type: 'image/png' });
    const secondImg = new File(['img-2'], 'back-view.png', { type: 'image/png' });
    await user.upload(fileInput, [firstImg, secondImg]);
    expect(await screen.findByText('Photo 1 description')).toBeInTheDocument();
    expect(screen.getByText('Photo 2 description')).toBeInTheDocument();
    expect((screen.getAllByPlaceholderText('e.g. Front view, indigo')[0] as HTMLInputElement).value).toBe('front view');

    await user.click(screen.getByRole('button', { name: 'Set photo 2 as main cover' }));
    expect((screen.getAllByPlaceholderText('e.g. Front view, indigo')[0] as HTMLInputElement).value).toBe('back view');

    await user.type(screen.getByLabelText('Product name'), 'Indigo Linen Kurta');
    await user.type(screen.getByLabelText('Colour for the sizes'), 'Indigo, Ivory');
    await user.click(screen.getByRole('button', { name: /^S$/ }));
    await user.click(screen.getByRole('button', { name: /^M$/ }));
    await user.click(screen.getByRole('button', { name: 'Add sizes' }));
    expect(screen.getAllByLabelText('Size').map((el) => (el as HTMLInputElement).value)).toEqual(['S', 'M', 'S', 'M']);
    expect(screen.getAllByLabelText('Colour').map((el) => (el as HTMLInputElement).value)).toEqual(['Indigo', 'Indigo', 'Ivory', 'Ivory']);

    await user.click(screen.getByRole('button', { name: 'Auto-fill empty SKUs' }));
    const skuValues = screen.getAllByLabelText('SKU').map((el) => (el as HTMLInputElement).value);
    expect(skuValues).toEqual(['INLIKU-INDI-S', 'INLIKU-INDI-M', 'INLIKU-IVOR-S', 'INLIKU-IVOR-M']);
  });

  it('computes live MRP discount preview, inserts product specifications, and tracks Section F readiness', async () => {
    const user = userEvent.setup();
    await renderApp(`${LIST}/new`, { persona: 'owner-multi' });
    const rail = await screen.findByLabelText('Review and submission summary');
    expect(within(rail).getByText('0 / 7')).toBeInTheDocument();

    await user.type(screen.getByLabelText('Product name'), 'Bandhani Festive Tunic');
    await waitFor(() => {
      expect(screen.getByLabelText('Category')).toBeEnabled();
    });
    await user.selectOptions(screen.getByLabelText('Category'), 'devfx-tunics');
    await user.type(screen.getByLabelText('Material / fabric'), 'Mulmul cotton');
    await user.type(screen.getByLabelText('Care instructions'), 'Cold hand wash');
    await user.type(screen.getByLabelText('Country of origin'), 'India');
    await user.click(screen.getByRole('button', { name: 'Add details to description' }));
    expect(screen.getByLabelText('Description', { exact: true })).toHaveValue(
      'Material & fabric: Mulmul cotton\nCare instructions: Cold hand wash\nCountry of origin: India',
    );

    await user.click(screen.getByRole('button', { name: 'Add photo placeholder' }));
    await user.type(screen.getByLabelText('Selling price (₹)'), '1500');
    await user.type(screen.getByLabelText(/Price before discount/), '2000');
    expect(await screen.findByText(/25% off/)).toBeInTheDocument();

    await user.click(screen.getByLabelText('One option only'));
    await user.type(screen.getByLabelText(/^SKU/), 'BFT-01');
    await user.type(screen.getByLabelText('Stock quantity'), '9');
    await user.type(screen.getByLabelText('HSN code'), '6206');

    await waitFor(() => {
      expect(within(rail).getByText('7 / 7')).toBeInTheDocument();
    });
  });
});

describe('Phase 4 KPIs, filtering, permissions, and detail workflow', () => {
  it('shows accurate catalog KPI counts, syncs quick status tabs, and filters by category, stock, and sort', async () => {
    const user = userEvent.setup();
    const { router } = await openList();
    const kpiRegion = await screen.findByLabelText('Catalog summary');
    expect(within(kpiRegion).getByText('24')).toBeInTheDocument();
    expect(within(kpiRegion).getByText('14')).toBeInTheDocument();

    // Hydrated SKU + MRP struck-through & discount percentage render for Handloom cotton kurta
    expect(await screen.findByText(/-17%/)).toBeInTheDocument();
    expect(await screen.findByText(/SKU HCK-IND/)).toBeInTheDocument();

    // Quick status tab syncs with select & URL
    const tabGroup = screen.getByRole('group', { name: 'Quick status tabs' });
    await user.click(within(tabGroup).getByRole('button', { name: /Changes requested/ }));
    expect(router.state.location.search).toContain('status=rejected');
    expect(screen.getByLabelText('Review status')).toHaveValue('rejected');

    // Category filter filters & resets cleanly
    await user.click(within(tabGroup).getByRole('button', { name: /^All/ }));
    await waitFor(() => {
      expect(screen.getByLabelText('Category')).toBeEnabled();
    });
    await user.selectOptions(screen.getByLabelText('Category'), 'devfx-kurtas');
    expect(await screen.findByText('Showing 1–3 of 3')).toBeInTheDocument();
    expect(screen.getByRole('button', { name: /Category: Kurtas/ })).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: 'Reset all' }));
    expect(await screen.findByText('Showing 1–10 of 24')).toBeInTheDocument();
  });

  it('lets the owner unlist and re-list an approved product with confirmation while staff sees no write actions', async () => {
    const user = userEvent.setup();
    const owner = await openList('owner-multi');
    const unlistBtn = await screen.findByRole('button', { name: 'Unlist Handloom cotton kurta' });
    await user.click(unlistBtn);

    const dialog = await screen.findByRole('dialog', { name: 'Unlist product' });
    await user.click(within(dialog).getByRole('button', { name: 'Unlist product' }));
    expect(await screen.findByText('Handloom cotton kurta has been unlisted from customers.')).toBeInTheDocument();

    const kpiRegion = screen.getByLabelText('Catalog summary');
    await waitFor(() => {
      expect(within(kpiRegion).getByText('13')).toBeInTheDocument();
    });

    owner.unmount();

    await openList('staff-single');
    expect(screen.queryByRole('button', { name: /Unlist / })).not.toBeInTheDocument();
    expect(screen.queryByRole('link', { name: /Edit / })).not.toBeInTheDocument();
  });

  it('switches photos in the detail gallery and links rejected review notes to editor sections', async () => {
    const user = userEvent.setup();
    const first = await renderApp(`${LIST}/devfx-handloom-cotton-kurta`, { persona: 'owner-multi' });
    expect(await screen.findByText('Cover photo')).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: 'Photo 2' }));
    expect(screen.getByText('Viewing photo 2 of 3')).toBeInTheDocument();
    first.unmount();

    await renderApp(`${LIST}/devfx-bandhani-stole`, { persona: 'owner-multi' });
    expect(await screen.findByLabelText('Jump to product sections to fix')).toBeInTheDocument();
    expect(screen.getByRole('link', { name: 'Photos' })).toHaveAttribute('href', `${LIST}/devfx-bandhani-stole/edit#section-images`);
  });

  it('shows plain "Verified (sample data)" HSN indicator on fixture Detail and Editor, reverting on edit', async () => {
    const user = userEvent.setup();
    const detail = await renderApp(`${LIST}/devfx-handloom-cotton-kurta`, { persona: 'owner-multi' });
    const detailLabel = await screen.findByText('Verified (sample data)');
    expect(detailLabel).toHaveClass('prd-verify-status');
    expect(detailLabel.closest('.badge')).toBeNull();
    expect(detailLabel.querySelector('.prd-dot--turquoise')).not.toBeNull();
    expect(screen.queryByText('Verified by MYOON')).not.toBeInTheDocument();
    expect(screen.getByText(/simulated with fixture data/)).toBeInTheDocument();
    detail.unmount();

    await renderApp(`${LIST}/devfx-chanderi-dupatta/edit`, { persona: 'owner-multi' });
    const editorLabel = await screen.findByText('Verified (sample data)');
    expect(editorLabel).toHaveClass('prd-verify-status');
    expect(screen.queryByText('Verified by MYOON')).not.toBeInTheDocument();

    const hsnInput = screen.getByLabelText('HSN code');
    await user.clear(hsnInput);
    await user.type(hsnInput, '6215');
    expect(screen.queryByText('Verified (sample data)')).not.toBeInTheDocument();
    expect(screen.getByText('Not verified yet')).toBeInTheDocument();
  });

  it('shows "Verified" in non-fixture mode only when backed by verified data and never for unverified HSN codes', async () => {
    const baseRepos = createFixtureRepositories({ latencyMs: 0 });
    await baseRepos.fixtureControls?.startSession('owner-multi');
    const prodLikeRepos = { ...baseRepos, mode: 'supabase' as const, fixtureControls: null };

    const verifiedView = await renderApp(`${LIST}/devfx-handloom-cotton-kurta`, { repositories: prodLikeRepos });
    const verifiedLabel = await screen.findByText('Verified');
    expect(verifiedLabel).toHaveClass('prd-verify-status');
    expect(screen.queryByText('Verified (sample data)')).not.toBeInTheDocument();
    expect(screen.queryByText(/simulated with fixture data/)).not.toBeInTheDocument();
    verifiedView.unmount();

    await renderApp(`${LIST}/devfx-chikankari-kurta`, { repositories: prodLikeRepos });
    expect(await screen.findByText('Not verified yet')).toBeInTheDocument();
    expect(screen.queryByText(/^Verified/)).not.toBeInTheDocument();
  });

  it('switches to card view at the <= 1200px breakpoint while keeping filters, pagination, and actions working', async () => {
    const user = userEvent.setup();
    const originalDescriptor = Object.getOwnPropertyDescriptor(window, 'matchMedia');
    Object.defineProperty(window, 'matchMedia', {
      configurable: true,
      writable: true,
      value: (query: string) => ({
        matches: query === PRODUCT_CARDS_MEDIA_QUERY,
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
      await openList();
      expect(await screen.findByRole('list', { name: 'Products in this store' })).toBeInTheDocument();
      expect(screen.queryByRole('table')).not.toBeInTheDocument();
      expect(screen.getByText('Showing 1–10 of 24')).toBeInTheDocument();

      await user.selectOptions(screen.getByLabelText('Review status'), 'draft');
      expect(await screen.findByText('Showing 1–3 of 3')).toBeInTheDocument();
      await user.click(screen.getByRole('button', { name: 'Reset all' }));
      expect(await screen.findByText('Showing 1–10 of 24')).toBeInTheDocument();
      expect(screen.getByRole('button', { name: 'Unlist Handloom cotton kurta' })).toBeInTheDocument();
    } finally {
      if (originalDescriptor !== undefined) {
        Object.defineProperty(window, 'matchMedia', originalDescriptor);
      } else {
        Reflect.deleteProperty(window, 'matchMedia');
      }
    }
  });
});

describe('size guide', () => {
  async function newSizedProduct(category = 'devfx-kurtas') {
    const user = userEvent.setup();
    await renderApp(`${LIST}/new`, { persona: 'owner-multi' });
    await user.type(await screen.findByLabelText('Product name'), 'Size guide kurta');
    await waitFor(() => {
      expect(screen.getByLabelText('Category')).toBeEnabled();
    });
    await user.selectOptions(screen.getByLabelText('Category'), category);
    await user.type(screen.getByLabelText('Colour for the sizes'), 'Indigo');
    await user.click(screen.getByRole('button', { name: 'S' }));
    await user.click(screen.getByRole('button', { name: 'M' }));
    await user.click(screen.getByRole('button', { name: 'Add sizes' }));
    const section = screen.getByRole('region', { name: 'D. Size guide' });
    return { user, section };
  }

  it('shows the category’s measurements for each existing size, with nothing pre-filled', async () => {
    const { user, section } = await newSizedProduct();
    for (const name of ['S chest (in)', 'S length (in)', 'M chest (in)', 'M sleeve length (in)']) {
      expect(within(section).getByLabelText(name)).toHaveValue('');
    }
    expect(within(section).getAllByText('Needs measurements')).toHaveLength(2);
    await user.selectOptions(screen.getByLabelText('Category'), 'devfx-dresses');
    expect(within(section).getByLabelText('S bust (in)')).toBeInTheDocument();
    expect(within(section).queryByLabelText('S chest (in)')).not.toBeInTheDocument();
    await user.selectOptions(screen.getByLabelText('Category'), 'devfx-accessories');
    expect(within(section).getByText('Size guides are not used for Accessories.')).toBeInTheDocument();
  });

  it('keeps entries when the category changes and changes back', async () => {
    const { user, section } = await newSizedProduct();
    await user.type(within(section).getByLabelText('S chest (in)'), '38');
    await user.selectOptions(screen.getByLabelText('Category'), 'devfx-dresses');
    expect(within(section).getByLabelText('S bust (in)')).toHaveValue('');
    await user.selectOptions(screen.getByLabelText('Category'), 'devfx-kurtas');
    expect(within(section).getByLabelText('S chest (in)')).toHaveValue('38');
  });

  it('converts the values, not just the label, and converts back without drift', async () => {
    const { user, section } = await newSizedProduct();
    await user.type(within(section).getByLabelText('S chest (in)'), '38');
    await user.click(within(section).getByRole('radio', { name: 'Centimetres' }));
    expect(within(section).getByLabelText('S chest (cm)')).toHaveValue('96.5');
    expect(within(section).getByRole('status')).toHaveTextContent('Converted from inches');
    await user.click(within(section).getByRole('radio', { name: 'Inches' }));
    expect(within(section).getByLabelText('S chest (in)')).toHaveValue('38');
  });

  it('flags invalid measurements and lists a missing chart before submitting', async () => {
    const { user, section } = await newSizedProduct();
    await user.type(within(section).getByLabelText('S chest (in)'), '0');
    await user.type(within(section).getByLabelText('M chest (in)'), '40.25');
    await user.click(screen.getByRole('button', { name: 'Save draft' }));
    const summary = await screen.findByRole('alert');
    expect(summary).toHaveTextContent('Size guide: Enter a value from 0.5 to 400 in');
    expect(summary).toHaveTextContent('Size guide: Enter a number like 38 or 38.5');
    await user.clear(within(section).getByLabelText('S chest (in)'));
    await user.clear(within(section).getByLabelText('M chest (in)'));
    await user.click(screen.getByRole('button', { name: 'Submit for review' }));
    await waitFor(() => {
      expect(screen.getByRole('alert')).toHaveTextContent('Size guide: Add a size guide for this product’s sizes');
    });
  });

  it('moves a removed size’s measurements aside, never to customers, and restores them', async () => {
    const { user, section } = await newSizedProduct();
    await user.type(within(section).getByLabelText('M chest (in)'), '40');
    await user.click(screen.getByRole('button', { name: 'Remove option 2' }));
    expect(within(section).queryByLabelText('M chest (in)')).not.toBeInTheDocument();
    expect(within(section).getByText('Removed sizes, not shown to customers')).toBeInTheDocument();
    expect(within(section).getByText(/Chest 40 in/)).toBeInTheDocument();
    await user.click(within(section).getByRole('button', { name: 'Restore size M' }));
    expect(within(section).getByLabelText('M chest (in)')).toHaveValue('40');
  });

  it('previews the customer chart, submits it, and shows it read-only on the product', async () => {
    const { user, section } = await newSizedProduct();
    await user.type(screen.getByLabelText('Description'), 'A synthetic kurta used by the size guide test.');
    await user.click(screen.getByRole('button', { name: 'Add photo placeholder' }));
    await user.type(screen.getByLabelText('Selling price (₹)'), '1899');
    const skus = ['SGK-S', 'SGK-M'];
    for (const [index, sku] of skus.entries()) {
      await user.type(screen.getAllByLabelText('SKU')[index] as HTMLElement, sku);
      await user.type(screen.getAllByLabelText('Stock')[index] as HTMLElement, '3');
    }
    await user.type(screen.getByLabelText('HSN code'), '6206');
    const preview = within(section).getByRole('figure', { name: 'Customer preview' });
    expect(preview).toHaveTextContent('Size guide not available yet');
    const values = [
      ['S', '38', '42'],
      ['M', '40', '43'],
    ] as const;
    for (const [size, chest, length] of values) {
      await user.type(within(section).getByLabelText(`${size} chest (in)`), chest);
      await user.type(within(section).getByLabelText(`${size} length (in)`), length);
    }
    await user.type(within(section).getByLabelText('Measured by'), 'Measured by our store');
    const chart = within(section).getByRole('figure', { name: 'Customer preview' });
    expect(within(chart).getByRole('table')).toHaveTextContent('SizeChest (in)Length (in)S3842M4043');
    expect(chart).toHaveTextContent('Source: Measured by our store');
    await user.click(screen.getByRole('button', { name: 'Submit for review' }));
    expect(await screen.findByText('Submitted for review.')).toBeInTheDocument();
    const panel = screen.getByRole('region', { name: 'Size guide' });
    expect(within(panel).getByRole('table')).toHaveTextContent('S3842M4043');
    expect(within(panel).queryByRole('textbox')).not.toBeInTheDocument();
  });

  it('staff see the approved chart read-only', async () => {
    await renderApp(`${LIST}/devfx-handloom-cotton-kurta`, { persona: 'staff-single' });
    const panel = await screen.findByRole('region', { name: 'Size guide' });
    expect(within(panel).getByText('Kurta and tunic size guide')).toBeInTheDocument();
    expect(within(panel).getByText('Source: Measured by Indigo Loom Studio (fixture values)')).toBeInTheDocument();
    expect(within(panel).queryByRole('textbox')).not.toBeInTheDocument();
  });

  it('an older approved product without a chart says so', async () => {
    await renderApp(`${LIST}/devfx-block-print-shirt`, { persona: 'owner-multi' });
    const panel = await screen.findByRole('region', { name: 'Size guide' });
    expect(within(panel).getByText('Size guide not available yet')).toBeInTheDocument();
  });
});
