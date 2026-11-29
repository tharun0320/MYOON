import type { CustomerSizeGuide } from '@myoon/contracts';

/**
 * The size guide as the Customer App's Size Guide sheet shows it
 * (customer_app product_size_guide.dart): title, a table with the size labels as
 * rows, the note, and "Source: …". Without a trustworthy chart it shows the same
 * "not available yet" message, never generic numbers.
 */
export function SizeGuidePreview({ chart, caption = 'Customer preview' }: { chart: CustomerSizeGuide | null; caption?: string }) {
  return (
    <figure className="sg-preview" aria-label={caption}>
      <figcaption className="sg-preview__caption">{caption}</figcaption>
      {chart === null ? (
        <div className="sg-preview__empty">
          <p className="sg-preview__empty-title">Size guide not available yet</p>
          <p>The store has not shared measurements for this product. Size labels follow the store’s own sizing.</p>
        </div>
      ) : (
        <>
          <p className="sg-preview__title">{chart.title}</p>
          <div className="sg-preview__scroll">
            <table className="sg-preview__table">
              <thead>
                <tr>
                  {chart.columns.map((column) => (
                    <th key={column} scope="col">
                      {column}
                    </th>
                  ))}
                </tr>
              </thead>
              <tbody>
                {chart.rows.map((row, index) => (
                  // Rows are size labels, unique within a chart; dimensions have one row.
                  <tr key={row[0] ?? String(index)}>
                    {row.map((cell, cellIndex) => (cellIndex === 0 && chart.columns[0] === 'Size' ? <th key="size" scope="row">{cell}</th> : <td key={chart.columns[cellIndex]} className="num">{cell}</td>))}
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
          {chart.note !== null && chart.note !== '' ? <p className="sg-preview__note">{chart.note}</p> : null}
          <p className="sg-preview__source">Source: {chart.source}</p>
        </>
      )}
    </figure>
  );
}
