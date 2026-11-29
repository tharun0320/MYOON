import type { ReactNode } from 'react';

export interface Column<Row> {
  key: string;
  header: string;
  render: (row: Row) => ReactNode;
  numeric?: boolean;
  /** Rendered as the row title when the table collapses on small screens. */
  primary?: boolean;
}

interface DataTableProps<Row> {
  caption: string;
  columns: readonly Column<Row>[];
  rows: readonly Row[];
  rowKey: (row: Row) => string;
}

function cellClass(column: Column<unknown>): string | undefined {
  const names = [column.numeric === true ? 'is-numeric' : '', column.primary === true ? 'is-primary' : ''].filter(Boolean);
  return names.length > 0 ? names.join(' ') : undefined;
}

/**
 * Semantic table when its container is wide; each row stacks into a labelled
 * card when the container is under 640px (container query, so it also works
 * inside narrow panels), using `data-label`. Phones never scroll sideways.
 */
export function DataTable<Row>({ caption, columns, rows, rowKey }: DataTableProps<Row>) {
  return (
    <div className="dtable-wrap">
      <table className="dtable">
        <caption className="visually-hidden">{caption}</caption>
        <thead>
          <tr>
            {columns.map((column) => (
              <th key={column.key} scope="col" className={column.numeric === true ? 'is-numeric' : undefined}>
                {column.header}
              </th>
            ))}
          </tr>
        </thead>
        <tbody>
          {rows.map((row) => (
            <tr key={rowKey(row)}>
              {columns.map((column) => (
                <td key={column.key} data-label={column.header} className={cellClass(column as Column<unknown>)}>
                  {column.render(row)}
                </td>
              ))}
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}
