import { render, screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { FilterDisclosure } from './FilterDisclosure';

function renderFilters(activeCount: number) {
  return render(
    <FilterDisclosure className="ord-filters" activeCount={activeCount}>
      <label>
        Payment
        <select defaultValue="all"><option value="all">All payments</option></select>
      </label>
    </FilterDisclosure>,
  );
}

describe('FilterDisclosure', () => {
  afterEach(() => { vi.restoreAllMocks(); });

  it('names the toggle with its active-filter count and points it at the filter group', () => {
    renderFilters(2);
    const toggle = screen.getByRole('button', { name: 'Filters, 2 active' });
    expect(toggle).toHaveAttribute('aria-expanded', 'false');
    expect(document.getElementById(toggle.getAttribute('aria-controls') ?? '')).toHaveClass('ord-filters');
  });

  it('opens on activation and Escape closes it with focus back on the toggle (phone layout)', async () => {
    // jsdom has no layout; on a phone the toggle is rendered, so it has an offsetParent.
    vi.spyOn(HTMLElement.prototype, 'offsetParent', 'get').mockReturnValue(document.body);
    const user = userEvent.setup();
    renderFilters(0);
    const toggle = screen.getByRole('button', { name: 'Filters' });
    await user.click(toggle);
    expect(toggle).toHaveAttribute('aria-expanded', 'true');
    await user.click(screen.getByLabelText('Payment'));
    await user.keyboard('{Escape}');
    expect(toggle).toHaveAttribute('aria-expanded', 'false');
    expect(toggle).toHaveFocus();
  });

  it('ignores Escape where the toggle is hidden (filters inline at 768px and wider)', async () => {
    vi.spyOn(HTMLElement.prototype, 'offsetParent', 'get').mockReturnValue(null);
    const user = userEvent.setup();
    renderFilters(0);
    const toggle = screen.getByRole('button', { name: 'Filters' });
    await user.click(toggle);
    await user.click(screen.getByLabelText('Payment'));
    await user.keyboard('{Escape}');
    expect(toggle).toHaveAttribute('aria-expanded', 'true');
    expect(screen.getByLabelText('Payment')).toHaveFocus();
  });
});
