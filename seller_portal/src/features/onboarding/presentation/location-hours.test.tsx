import { describe, expect, it, vi } from 'vitest';
import { fireEvent, screen, waitFor } from '@testing-library/react';
import userEvent, { type UserEvent } from '@testing-library/user-event';
import { EMPTY_APPLICATION_CONTENT, RequestIdSchema } from '@myoon/contracts';
import { createNotConfiguredRepositories } from '../../../app/not-configured-repositories';
import { createFixtureRepositories } from '../../../fixtures';
import { renderApp } from '../../../test/render-app';

// Whole-form journeys with many fields; see onboarding.test.tsx for the reasoning.
vi.setConfig({ testTimeout: 15_000 });

const URL_PATH = '/onboarding/location';
const heading = () => screen.findByRole('heading', { level: 1, name: 'Where is your store located?' });
const save = (user: UserEvent) => user.click(screen.getByRole('button', { name: 'Save and continue' }));
const time = (label: string) => screen.getByLabelText(label);
/** jsdom has no time picker; set the value the way the browser would report it. */
const setTime = (label: string, value: string) => {
  fireEvent.change(time(label), { target: { value } });
};

async function fillAddress(user: UserEvent) {
  await user.type(screen.getByRole('textbox', { name: 'Address line 1' }), '12, Sample Street');
  await user.type(screen.getByRole('textbox', { name: /Landmark/ }), 'Opposite the park');
  await user.type(screen.getByRole('textbox', { name: 'PIN code' }), '600001');
  await user.type(screen.getByRole('textbox', { name: 'City / Town' }), 'Chennai');
  await user.selectOptions(screen.getByRole('combobox', { name: 'State' }), '33');
}

describe('Screen 4: location and hours (/onboarding/location)', () => {
  it('opens on step 4 of 7 with steps 1–3 complete and India as the country', async () => {
    await renderApp(URL_PATH, { persona: 'newcomer' });
    await heading();
    expect(screen.getByText('Step 4 of 7')).toBeInTheDocument();
    const steps = screen.getByRole('navigation', { name: 'Seller registration steps' });
    expect(steps).toHaveTextContent('Store profile, completed');
    expect(steps).toHaveTextContent('Location and hours, current step');
    expect(screen.getByText('India')).toBeInTheDocument();
    expect(screen.getAllByRole('switch', { name: /^Open on / })).toHaveLength(7);
    expect(screen.getByRole('link', { name: 'Back' })).toHaveAttribute('href', '/onboarding/store');
    expect(screen.getByText('Add your store address and business hours.')).toBeInTheDocument();
  });

  it('has no customer pickup option: three sections, address, location and hours', async () => {
    await renderApp(URL_PATH, { persona: 'newcomer' });
    await heading();
    expect(screen.getAllByRole('heading', { level: 2 }).map((h) => h.textContent)).toEqual(['Store address', 'Store location', 'Business hours']);
    expect(screen.queryByText(/pickup/i)).not.toBeInTheDocument();
    expect(screen.queryByText(/collect orders/i)).not.toBeInTheDocument();
    // Only the seven day switches remain.
    expect(screen.getAllByRole('switch').map((s) => s.getAttribute('aria-label'))).toEqual([
      'Open on Monday',
      'Open on Tuesday',
      'Open on Wednesday',
      'Open on Thursday',
      'Open on Friday',
      'Open on Saturday',
      'Open on Sunday',
    ]);
  });

  it('says plainly that map selection is not available: one note, no placeholder, no button, no coordinates', async () => {
    await renderApp(URL_PATH, { persona: 'newcomer' });
    await heading();
    expect(screen.getByText('Map selection isn’t available yet. Your store address will be used during application review.')).toBeInTheDocument();
    expect(screen.queryByRole('button', { name: 'Confirm location' })).not.toBeInTheDocument();
    expect(screen.queryByText(/Map pinning/)).not.toBeInTheDocument();
    expect(screen.queryByRole('textbox', { name: /latitude|longitude/i })).not.toBeInTheDocument();
    expect(screen.queryByText(/verified/i)).not.toBeInTheDocument();
  });

  it('reports required address fields, a bad PIN and missing hours, and focuses the first problem', async () => {
    const user = userEvent.setup();
    const { router } = await renderApp(URL_PATH, { persona: 'newcomer' });
    await heading();
    await user.type(screen.getByRole('textbox', { name: 'PIN code' }), '60a01');
    expect(screen.getByRole('textbox', { name: 'PIN code' })).toHaveValue('6001');
    await save(user);
    expect(screen.getByText('Enter the building, street or premises.')).toBeInTheDocument();
    expect(screen.getByText('Enter a 6-digit PIN code.')).toBeInTheDocument();
    expect(screen.getByText('Enter the city or town.')).toBeInTheDocument();
    expect(screen.getByText('Choose the state.')).toBeInTheDocument();
    // One schedule message, not seven.
    expect(screen.getAllByText(/Add opening and closing times/)).toHaveLength(1);
    expect(screen.queryByText(/Monday: enter/)).not.toBeInTheDocument();
    expect(screen.getByRole('textbox', { name: 'Address line 1' })).toHaveFocus();
    expect(router.state.location.pathname).toBe(URL_PATH);
  });

  it('builds a week: copy Monday, close a day, keep its times, and accept an overnight close', async () => {
    const user = userEvent.setup();
    await renderApp(URL_PATH, { persona: 'newcomer' });
    await heading();
    expect(screen.getByRole('button', { name: /Copy Monday/ })).toBeDisabled();
    setTime('Monday opening time', '09:00');
    setTime('Monday closing time', '21:00');
    await user.click(screen.getByRole('button', { name: /Copy Monday/ }));
    expect(time('Saturday opening time')).toHaveValue('09:00');

    await user.click(screen.getByRole('switch', { name: 'Open on Sunday' }));
    expect(screen.queryByLabelText('Sunday opening time')).not.toBeInTheDocument();
    await user.click(screen.getByRole('switch', { name: 'Open on Sunday' }));
    expect(time('Sunday opening time')).toHaveValue('09:00');

    setTime('Friday closing time', '01:00');
    expect(screen.getByText('Closes next day')).toBeInTheDocument();
  });

  it('saves the address to the application and the rest to the proposed store location, then goes on to Screen 5', async () => {
    const user = userEvent.setup();
    const repositories = createFixtureRepositories({ latencyMs: 0 });
    await repositories.fixtureControls?.startSession('newcomer');
    await repositories.applications.save({
      applicationId: null,
      expectedRevision: null,
      content: { ...EMPTY_APPLICATION_CONTENT, storeName: 'Kept Store', gstin: '33ABCDE1234F1Z7', legalName: 'Kept Legal' },
      requestId: RequestIdSchema.parse(crypto.randomUUID()),
    });
    const { router } = await renderApp(URL_PATH, { repositories });
    await heading();
    await fillAddress(user);
    setTime('Monday opening time', '09:00');
    setTime('Monday closing time', '21:00');
    await user.click(screen.getByRole('button', { name: /Copy Monday/ }));
    await user.click(screen.getByRole('switch', { name: 'Open on Sunday' }));
    setTime('Friday closing time', '01:00');
    await save(user);
    await waitFor(() => {
      expect(router.state.location.pathname).toBe('/onboarding/bank');
    });

    const content = (await repositories.applications.get())?.content;
    expect(content).toMatchObject({ addressLine1: '12, Sample Street', addressLine2: '', city: 'Chennai', stateCode: '33', postalCode: '600001' });
    expect(content?.storeName).toBe('Kept Store');
    const details = await repositories.storeLocation.get();
    expect(details?.landmark).toBe('Opposite the park');
    expect(details).not.toHaveProperty('customerPickup');
    expect(details?.weeklyHours).toHaveLength(6);
    expect(details?.weeklyHours.find((hour) => hour.isoWeekday === 5)).toEqual({ isoWeekday: 5, opensAt: '09:00', closesAt: '01:00' });
    expect(details?.weeklyHours.some((hour) => hour.isoWeekday === 7)).toBe(false);
  });

  it('hints, without blocking, when a registered GSTIN is from another state', async () => {
    const user = userEvent.setup();
    const repositories = createFixtureRepositories({ latencyMs: 0 });
    await repositories.fixtureControls?.startSession('newcomer');
    await repositories.applications.save({
      applicationId: null,
      expectedRevision: null,
      content: { ...EMPTY_APPLICATION_CONTENT, gstin: '33ABCDE1234F1Z7' },
      requestId: RequestIdSchema.parse(crypto.randomUUID()),
    });
    await renderApp(URL_PATH, { repositories });
    await heading();
    await user.selectOptions(screen.getByRole('combobox', { name: 'State' }), '29');
    expect(screen.getByRole('combobox', { name: 'State' })).toHaveAccessibleDescription(/registered in Tamil Nadu/);
    await user.selectOptions(screen.getByRole('combobox', { name: 'State' }), '33');
    expect(screen.queryByText(/registered in Tamil Nadu/)).not.toBeInTheDocument();
  });

  it('a returning seller sees saved landmark and hours', async () => {
    const repositories = createFixtureRepositories({ latencyMs: 0 });
    await repositories.fixtureControls?.startSession('newcomer');
    await repositories.storeLocation.save({ landmark: 'Saved landmark', weeklyHours: [{ isoWeekday: 2, opensAt: '10:00', closesAt: '19:00' }] });
    await renderApp(URL_PATH, { repositories });
    await heading();
    expect(screen.getByRole('textbox', { name: /Landmark/ })).toHaveValue('Saved landmark');
    expect(screen.getByRole('switch', { name: 'Open on Tuesday' })).toBeChecked();
    expect(time('Tuesday opening time')).toHaveValue('10:00');
    expect(screen.getByRole('switch', { name: 'Open on Monday' })).not.toBeChecked();
  });

  it('a submitted application cannot be changed here', async () => {
    await renderApp(URL_PATH, { persona: 'applicant' });
    expect(await screen.findByText(/can no longer be changed here/)).toBeInTheDocument();
  });

  it('needs a signed-in seller', async () => {
    await renderApp(URL_PATH, { repositories: createNotConfiguredRepositories() });
    expect(await screen.findByRole('link', { name: 'Go to sign-in' })).toHaveAttribute('href', '/sign-in?returnTo=%2Fonboarding%2Flocation');
  });
});
