import { fireEvent, render, screen } from '@testing-library/react';
import { RepositoryError } from '@myoon/contracts';
import { MemoryRouter } from 'react-router';
import { ProductThumb } from '../../features/products/presentation/ProductThumb';
import { DataTable } from './DataTable';
import { TextField } from './Field';
import { EmptyState, ErrorState, PermissionDeniedState } from './States';

describe('shared UI', () => {
  it('labels each table cell for the stacked phone layout', () => {
    render(
      <DataTable
        caption="Rows"
        rowKey={(row) => row.id}
        rows={[{ id: 'a', qty: 2 }]}
        columns={[
          { key: 'id', header: 'Id', primary: true, render: (row) => row.id },
          { key: 'qty', header: 'Quantity', numeric: true, render: (row) => row.qty },
        ]}
      />,
    );
    expect(screen.getByRole('table', { name: 'Rows' })).toBeInTheDocument();
    expect(screen.getByRole('cell', { name: '2' })).toHaveAttribute('data-label', 'Quantity');
  });

  it('connects field labels, hints and errors', () => {
    render(<TextField label="Store name" hint="As customers will see it" error="Required" />);
    const input = screen.getByLabelText('Store name');
    expect(input).toHaveAttribute('aria-invalid', 'true');
    const describedBy = input.getAttribute('aria-describedby')?.split(' ') ?? [];
    expect(describedBy).toHaveLength(2);
    // Field errors are linked by aria-describedby; forms announce them once through an error summary.
    expect(document.getElementById(describedBy[1] ?? '')).toHaveTextContent('Required');
  });

  it('describes typed repository errors', () => {
    render(<ErrorState error={new RepositoryError('conflict', 'x')} />);
    expect(screen.getByText('Updated elsewhere')).toBeInTheDocument();
  });

  it('falls back to a generic message for unknown errors', () => {
    render(<ErrorState error={new Error('raw internal detail')} />);
    expect(screen.getByText('Something went wrong')).toBeInTheDocument();
    expect(screen.queryByText('raw internal detail')).not.toBeInTheDocument();
  });

  it('renders empty and permission-denied states', () => {
    render(
      <MemoryRouter>
        <EmptyState title="Nothing here" />
        <PermissionDeniedState what="team management" storePath="/s/x" />
      </MemoryRouter>,
    );
    expect(screen.getByText('Nothing here')).toBeInTheDocument();
    expect(screen.getByText('Your role cannot open team management')).toBeInTheDocument();
    expect(screen.getByRole('link', { name: 'Back to dashboard' })).toHaveAttribute('href', '/s/x');
  });

  it('renders published product image and falls back cleanly on load error', () => {
    render(
      <ProductThumb
        image={{ kind: 'published', id: 'img-1', url: 'https://cdn.example.invalid/kurta.jpg', altText: 'Indigo kurta' }}
        name="Handloom cotton kurta"
        size="sm"
      />,
    );
    const img = screen.getByRole('img', { name: 'Indigo kurta' });
    expect(img).toHaveAttribute('src', 'https://cdn.example.invalid/kurta.jpg');
    fireEvent.error(img);
    expect(screen.queryByRole('img', { name: 'Indigo kurta' })?.tagName).not.toBe('IMG');
    expect(screen.getByRole('img', { name: 'Indigo kurta' })).toHaveClass('thumb--fallback');
  });

  it('renders synthetic preview image for placeholder and falls back to initial tile if it fails', () => {
    render(
      <ProductThumb
        image={{ kind: 'placeholder', id: 'img-2', tone: 1, altText: 'Chanderi dupatta' }}
        name="Chanderi dupatta"
        size="sm"
        previewSrc="/assets/chanderi.jpg"
      />,
    );
    const img = screen.getByRole('img', { name: 'Synthetic preview: Chanderi dupatta' });
    expect(img).toHaveAttribute('src', '/assets/chanderi.jpg');
    fireEvent.error(img);
    expect(screen.getByRole('img', { name: 'Placeholder photo: Chanderi dupatta' })).toHaveClass('thumb--placeholder');
  });

  it('renders neutral empty tile when product has no image', () => {
    render(<ProductThumb image={null} name="Cotton lounge set" size="sm" previewSrc="/assets/ignored.jpg" />);
    const tile = screen.getByRole('img', { name: 'No photo for Cotton lounge set' });
    expect(tile).toHaveClass('thumb--empty');
    expect(screen.queryByRole('img', { name: /Synthetic preview/ })).not.toBeInTheDocument();
  });
});
