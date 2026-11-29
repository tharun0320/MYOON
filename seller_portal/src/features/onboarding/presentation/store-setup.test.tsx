import { beforeEach, describe, expect, it, vi } from 'vitest';
import { screen, waitFor, within } from '@testing-library/react';
import userEvent, { type UserEvent } from '@testing-library/user-event';
import { EMPTY_APPLICATION_CONTENT, RequestIdSchema } from '@myoon/contracts';
import { createFixtureRepositories } from '../../../fixtures';
import { renderApp } from '../../../test/render-app';

// Whole-form journeys with typing and uploads; see onboarding.test.tsx for the reasoning.
vi.setConfig({ testTimeout: 15_000 });

const URL_PATH = '/onboarding/store';
const heading = () => screen.findByRole('heading', { level: 1, name: 'Set up your store' });
const save = (user: UserEvent) => user.click(screen.getByRole('button', { name: 'Save and continue' }));
const png = (name: string, bytes = 1024) => new File([new Uint8Array(bytes)], name, { type: 'image/png' });
const uploadInput = (slot: 'logo' | 'storefront') => {
  const input = document.querySelector<HTMLInputElement>(`.sp-upload--${slot} input[type=file]`);
  if (input === null) throw new Error(`no ${slot} file input`);
  return input;
};

// jsdom has no object URLs; count what the page creates and releases.
const created: string[] = [];
const revoked: string[] = [];
beforeEach(() => {
  created.length = 0;
  revoked.length = 0;
  Object.defineProperty(URL, 'createObjectURL', {
    configurable: true,
    writable: true,
    value: (blob: Blob) => {
      const url = `blob:test/${String(created.length + 1)}-${blob instanceof File ? blob.name : 'blob'}`;
      created.push(url);
      return url;
    },
  });
  Object.defineProperty(URL, 'revokeObjectURL', {
    configurable: true,
    writable: true,
    value: (url: string) => {
      revoked.push(url);
    },
  });
});

async function fillRequired(user: UserEvent) {
  await user.type(screen.getByRole('textbox', { name: 'Store name' }), 'Sample Threads');
  await user.type(screen.getByRole('textbox', { name: 'Store owner name' }), 'Sample Owner');
  await user.selectOptions(screen.getByRole('combobox', { name: 'Business type' }), 'partnership');
  await user.click(screen.getByRole('checkbox', { name: 'Footwear' }));
  await user.click(screen.getByRole('checkbox', { name: 'Electronics' }));
}

describe('Screen 3: store profile (/onboarding/store)', () => {
  it('opens on step 3 of 7 with the first two steps complete', async () => {
    await renderApp(URL_PATH, { persona: 'newcomer' });
    await heading();
    expect(screen.getByText('Step 3 of 7')).toBeInTheDocument();
    expect(screen.getByText('Add the details customers will see when they shop from your store on MYOON.')).toBeInTheDocument();
    const steps = screen.getByRole('navigation', { name: 'Seller registration steps' });
    expect(steps).toHaveTextContent('Create account, completed');
    expect(steps).toHaveTextContent('Business and tax, completed');
    expect(steps).toHaveTextContent('Store profile, current step');
    expect(steps).toHaveTextContent('Location and hours, not started');
    expect(screen.getByRole('link', { name: 'Back' })).toHaveAttribute('href', '/onboarding/business');
    expect(screen.getByText('You can change these details until you submit your application.')).toBeInTheDocument();
  });

  it('asks for the required fields, marks them and focuses the first', async () => {
    const user = userEvent.setup();
    const { router } = await renderApp(URL_PATH, { persona: 'newcomer' });
    await heading();
    await save(user);
    expect(screen.getByText('Enter your store name.')).toBeInTheDocument();
    expect(screen.getByText('Enter the store owner’s full name.')).toBeInTheDocument();
    expect(screen.getByText('Choose your business type.')).toBeInTheDocument();
    expect(screen.getByText('Choose at least one category.')).toBeInTheDocument();
    expect(screen.getByRole('textbox', { name: 'Store name' })).toHaveFocus();
    expect(screen.getByRole('textbox', { name: 'Store name' })).toHaveAttribute('aria-invalid', 'true');
    expect(router.state.location.pathname).toBe(URL_PATH);
  });

  it('reports a missing category once, without marking the search box or the list, and focuses the first checkbox', async () => {
    const user = userEvent.setup();
    await renderApp(URL_PATH, { persona: 'newcomer' });
    await heading();
    await user.type(screen.getByRole('textbox', { name: 'Store name' }), 'Sample Threads');
    await user.type(screen.getByRole('textbox', { name: 'Store owner name' }), 'Sample Owner');
    await user.selectOptions(screen.getByRole('combobox', { name: 'Business type' }), 'other');
    await save(user);

    expect(screen.getAllByText('Choose at least one category.')).toHaveLength(1);
    const search = screen.getByRole('searchbox', { name: 'Search categories' });
    expect(search).not.toHaveAttribute('aria-invalid');
    const group = screen.getByRole('group', { name: 'What will you sell?' });
    expect(group).not.toHaveClass('has-error');
    expect(group.closest('.has-error')).toBeNull();
    expect(group).toHaveAccessibleDescription(/Choose at least one category./);
    const first = screen.getByRole('checkbox', { name: 'Fashion and apparel' });
    expect(first).toHaveFocus();
    expect(first).toHaveAccessibleDescription('Choose at least one category.');

    // Ticking any category clears the message.
    await user.click(screen.getByRole('checkbox', { name: 'Footwear' }));
    expect(screen.queryByText('Choose at least one category.')).not.toBeInTheDocument();
    expect(first).not.toHaveAccessibleDescription(/Choose at least one category/);
  });

  it('with the list filtered, focus goes to the first category still shown', async () => {
    const user = userEvent.setup();
    await renderApp(URL_PATH, { persona: 'newcomer' });
    await heading();
    await user.type(screen.getByRole('textbox', { name: 'Store name' }), 'Sample Threads');
    await user.type(screen.getByRole('textbox', { name: 'Store owner name' }), 'Sample Owner');
    await user.selectOptions(screen.getByRole('combobox', { name: 'Business type' }), 'other');
    await user.type(screen.getByRole('searchbox', { name: 'Search categories' }), 'toys');
    await save(user);
    expect(screen.getByRole('checkbox', { name: 'Toys and games' })).toHaveFocus();
  });

  it('finds categories by search and summarises the choice', async () => {
    const user = userEvent.setup();
    await renderApp(URL_PATH, { persona: 'newcomer' });
    await heading();
    expect(screen.getAllByRole('checkbox')).toHaveLength(16);
    await user.type(screen.getByRole('searchbox', { name: 'Search categories' }), 'beau');
    expect(screen.getAllByRole('checkbox')).toHaveLength(1);
    await user.click(screen.getByRole('checkbox', { name: 'Beauty and personal care' }));
    await user.clear(screen.getByRole('searchbox', { name: 'Search categories' }));
    await user.click(screen.getByRole('checkbox', { name: 'Home and living' }));
    expect(screen.getByText('2 selected:')).toBeInTheDocument();
    await user.type(screen.getByRole('searchbox', { name: 'Search categories' }), 'zzz');
    expect(screen.getByText(/No category matches/)).toBeInTheDocument();
    await user.clear(screen.getByRole('searchbox', { name: 'Search categories' }));
    await user.click(screen.getByRole('button', { name: 'Clear' }));
    expect(screen.getByText('No categories chosen yet.')).toBeInTheDocument();
  });

  it('keeps the logo and the storefront photo separate, refuses unsuitable files, and releases previews', async () => {
    const user = userEvent.setup({ applyAccept: false });
    await renderApp(URL_PATH, { persona: 'newcomer' });
    await heading();
    expect(screen.getByRole('button', { name: 'Upload logo' })).toBeInTheDocument();
    expect(screen.getByRole('button', { name: 'Upload photo' })).toBeInTheDocument();

    await user.upload(uploadInput('logo'), png('logo.png'));
    expect(screen.getByRole('img', { name: 'Store logo preview' })).toHaveAttribute('src', created[0]);
    expect(screen.queryByRole('img', { name: 'Storefront photo preview' })).not.toBeInTheDocument();
    expect(screen.getByRole('button', { name: 'Upload photo' })).toBeInTheDocument();
    // Each box says, on its own, that the image is only previewed.
    const logoBox = screen.getByRole('region', { name: 'Store logo' });
    const storefrontBox = screen.getByRole('region', { name: 'Storefront photo' });
    expect(within(logoBox).getByText('Preview only — not uploaded')).toBeInTheDocument();
    expect(within(storefrontBox).queryByText('Preview only — not uploaded')).not.toBeInTheDocument();
    expect(within(logoBox).queryByText(/saved/i)).not.toBeInTheDocument();

    await user.upload(uploadInput('storefront'), new File(['x'], 'shop.gif', { type: 'image/gif' }));
    expect(screen.getByText('Choose a JPG, PNG or WebP image.')).toBeInTheDocument();
    await user.upload(uploadInput('storefront'), png('huge.png', 5 * 1024 * 1024 + 1));
    expect(screen.getByText('Choose an image of 5 MB or less.')).toBeInTheDocument();
    await user.upload(uploadInput('storefront'), png('shop.png'));
    expect(screen.getByRole('img', { name: 'Storefront photo preview' })).toHaveAttribute('src', created[1]);
    expect(screen.getByRole('img', { name: 'Store logo preview' })).toHaveAttribute('src', created[0]);
    expect(within(storefrontBox).getByText('Preview only — not uploaded')).toBeInTheDocument();
    expect(screen.getAllByText('Preview only — not uploaded')).toHaveLength(2);

    // Replacing the logo releases its old preview; removing it releases the new one.
    await user.upload(uploadInput('logo'), png('logo-2.png'));
    expect(revoked).toContain(created[0]);
    await user.click(screen.getByRole('button', { name: 'Remove store logo' }));
    expect(revoked).toContain(created[2]);
    expect(screen.queryByRole('img', { name: 'Store logo preview' })).not.toBeInTheDocument();
    expect(screen.getByRole('button', { name: 'Upload logo' })).toHaveFocus();
    expect(screen.getByRole('img', { name: 'Storefront photo preview' })).toBeInTheDocument();
    expect(within(storefrontBox).getByText('Preview only — not uploaded')).toBeInTheDocument();
    expect(screen.getAllByText('Preview only — not uploaded')).toHaveLength(1);
  });

  it('saves the contract fields to the application and the rest to the proposed store profile, then goes on to Screen 4', async () => {
    const user = userEvent.setup();
    const repositories = createFixtureRepositories({ latencyMs: 0 });
    await repositories.fixtureControls?.startSession('newcomer');
    await repositories.applications.save({
      applicationId: null,
      expectedRevision: null,
      content: { ...EMPTY_APPLICATION_CONTENT, legalName: 'Sample Threads Private Limited', gstin: '33ABCDE1234F1Z7', description: 'Keep me' },
      requestId: RequestIdSchema.parse(crypto.randomUUID()),
    });
    const { router } = await renderApp(URL_PATH, { repositories });
    await heading();
    await fillRequired(user);
    await user.upload(uploadInput('logo'), png('logo.png'));
    await save(user);
    await waitFor(() => {
      expect(router.state.location.pathname).toBe('/onboarding/location');
    });
    const content = (await repositories.applications.get())?.content;
    expect(content?.storeName).toBe('Sample Threads');
    expect(content?.contactName).toBe('Sample Owner');
    expect(content?.businessType).toBe('partnership');
    // The store name need not match the legal name, and nothing else is touched.
    expect(content?.legalName).toBe('Sample Threads Private Limited');
    expect(content?.description).toBe('Keep me');
    expect(content?.fashionGroups).toEqual([]);
    const extras = await repositories.storeProfile.get();
    expect(extras?.categories).toEqual(['footwear', 'electronics']);
    expect(extras?.logo?.fileName).toBe('logo.png');
    expect(extras?.storefront).toBeNull();
  });

  it('a returning seller sees saved details and images, and can keep them', async () => {
    const user = userEvent.setup();
    const repositories = createFixtureRepositories({ latencyMs: 0 });
    await repositories.fixtureControls?.startSession('newcomer');
    await repositories.applications.save({
      applicationId: null,
      expectedRevision: null,
      content: { ...EMPTY_APPLICATION_CONTENT, storeName: 'Saved Store', contactName: 'Saved Owner', businessType: 'llp' },
      requestId: RequestIdSchema.parse(crypto.randomUUID()),
    });
    await repositories.storeProfile.save({ categories: ['jewellery'], logo: { kind: 'keep' }, storefront: { kind: 'replace', file: png('front.png') } });
    const { router } = await renderApp(URL_PATH, { repositories });
    await heading();
    expect(screen.getByRole('textbox', { name: 'Store name' })).toHaveValue('Saved Store');
    expect(screen.getByRole('combobox', { name: 'Business type' })).toHaveValue('llp');
    expect(screen.getByRole('checkbox', { name: 'Jewellery' })).toBeChecked();
    const storefront = screen.getByRole('region', { name: 'Storefront photo' });
    expect(within(storefront).getByText('front.png')).toBeInTheDocument();
    // Kept from the fixture's memory: still only a preview, never shown as uploaded or saved.
    expect(within(storefront).getByText('Preview only — not uploaded')).toBeInTheDocument();
    await save(user);
    await waitFor(() => {
      expect(router.state.location.pathname).toBe('/onboarding/location');
    });
    expect((await repositories.storeProfile.get())?.storefront?.fileName).toBe('front.png');
  });

  it('a submitted application cannot be changed here', async () => {
    await renderApp(URL_PATH, { persona: 'applicant' });
    expect(await screen.findByText(/can no longer be changed here/)).toBeInTheDocument();
    expect(screen.queryByRole('textbox', { name: 'Store name' })).not.toBeInTheDocument();
  });
});
