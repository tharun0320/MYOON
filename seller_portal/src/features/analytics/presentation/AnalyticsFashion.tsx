import { useId, useState } from 'react';
import { Link } from 'react-router';
import { useRepositories } from '../../../app/repositories';
import { ButtonLink } from '../../../shared/ui/Button';
import { Icon } from '../../../shared/ui/Icon';
import { ProductThumb } from '../../products/presentation/ProductThumb';
import { useActiveStore } from '../../stores/active-store';
import type { AnalyticsCategory, AnalyticsInventory, AnalyticsProduct, AnalyticsReport, AnalyticsStockRow } from '../domain/analytics-types';
import { analyticsNumber, analyticsTimestamp } from './analytics-format';

type ProductSort = 'units' | 'orders' | 'name';

function ProductPerformance({ products, itemCoverage }: Pick<AnalyticsReport, 'products' | 'itemCoverage'>) {
  const { basePath } = useActiveStore();
  const { fixtureControls } = useRepositories();
  const [sort, setSort] = useState<ProductSort>('units');
  const headingId = useId();
  const sorted = [...products].sort((a, b) => (sort === 'name' ? 0 : b[sort] - a[sort]) || a.name.localeCompare(b.name));
  return (
    <section className="an-panel" data-testid="analytics-products" aria-labelledby={headingId}>
      <div className="an-panel__head">
        <div><h2 id={headingId}>Product performance</h2><p>Recorded products from delivered orders in this period.</p></div>
        {products.length > 0 && (
          <label className="an-select">
            <span className="visually-hidden">Sort products</span>
            <select value={sort} onChange={(event) => { setSort(event.target.value as ProductSort); }}>
              <option value="units">Most delivered units</option>
              <option value="orders">Most delivered orders</option>
              <option value="name">Product name</option>
            </select>
          </label>
        )}
      </div>
      {products.length > 0 ? (
        <table className="an-table an-products">
          <caption className="visually-hidden">Delivered product performance</caption>
          <thead><tr><th scope="col">Product</th><th scope="col">Delivered units</th><th scope="col">Delivered orders</th></tr></thead>
          <tbody>
            {sorted.map((product) => (
              <tr key={product.id}>
                <th scope="row">
                  <div className="an-product">
                    <ProductThumb image={product.image} name={product.name} size="sm"
                      previewSrc={product.catalogAvailable ? fixtureControls?.getDemoThumbnail?.(product.id) ?? null : null} />
                    <span>
                      {product.catalogAvailable ? (
                        <Link to={`${basePath}/products/${encodeURIComponent(product.id)}`}>{product.name}<Icon name="chevronRight" size={14} /></Link>
                      ) : (
                        <><strong>{product.name}</strong><small>Catalog details unavailable</small></>
                      )}
                    </span>
                  </div>
                </th>
                <td>{analyticsNumber(product.units)}</td><td>{analyticsNumber(product.orders)}</td>
              </tr>
            ))}
          </tbody>
        </table>
      ) : <p className="an-quiet">{itemCoverage === 'unavailable' ? 'Delivered product records are unavailable.' : 'No delivered products in the observed records.'}</p>}
      {itemCoverage === 'incomplete' && <p className="an-table-note">Some delivered item records or quantities are missing. Product figures show recorded values.</p>}
    </section>
  );
}

function CategoryPerformance({ categories }: { categories: readonly AnalyticsCategory[] }) {
  const headingId = useId();
  const max = Math.max(1, ...categories.map(({ units }) => units));
  const total = categories.reduce((sum, { units }) => sum + units, 0);
  return (
    <section className="an-panel" data-testid="analytics-categories" aria-labelledby={headingId}>
      <div className="an-panel__head">
        <div><h2 id={headingId}>Units by current category</h2><p>Delivered units grouped using today’s catalog categories.</p></div>
      </div>
      {categories.length ? (
        <>
          <table className="an-table an-categories">
            <caption className="visually-hidden">Delivered units by current category</caption>
            <thead><tr><th scope="col">Current category</th><th scope="col">Delivered units</th></tr></thead>
            <tbody>{categories.map((category) => (
              <tr key={category.id ?? 'unknown'}>
                <th scope="row">{category.name}<span className="an-category-track" aria-hidden="true"><span style={{ width: `${category.units / max * 100}%` }} /></span></th>
                <td>{analyticsNumber(category.units)}</td>
              </tr>
            ))}</tbody>
          </table>
          <p className="an-table-note">{analyticsNumber(total)} recorded delivered units across the categories shown.</p>
        </>
      ) : <p className="an-quiet">No category units in the observed records.</p>}
    </section>
  );
}

function VariantPerformance({ products }: { products: readonly AnalyticsProduct[] }) {
  const [productId, setProductId] = useState<string | null>(null);
  const headingId = useId();
  const product = products.find(({ id }) => id === productId) ?? products[0];
  return (
    <section className="an-panel" data-testid="analytics-variants" aria-labelledby={headingId}>
      <div className="an-panel__head">
        <div><h2 id={headingId}>Variant performance</h2><p>Size, colour and variant identity recorded when the order was placed.</p></div>
      </div>
      {product ? (
        <>
          <label className="an-select an-variant-select">
            <span className="visually-hidden">Product for variant performance</span>
            <select value={product.id} onChange={(event) => { setProductId(event.target.value); }}>
              {products.map(({ id, name }) => <option value={id} key={id}>{name}</option>)}
            </select>
          </label>
          {product.variants.length ? (
            <table className="an-table an-variants">
              <caption className="visually-hidden">Recorded product variants</caption>
              <thead><tr><th scope="col">Size</th><th scope="col">Colour</th><th scope="col">Variant ID</th><th scope="col">Delivered units</th></tr></thead>
              <tbody>{product.variants.map(({ variantId, size, color, units }) => (
                <tr key={JSON.stringify([variantId, size, color])}>
                  <td>{size ?? 'Unknown'}</td><td>{color ?? 'Unknown'}</td><td>{variantId ?? 'Unknown'}</td><td>{analyticsNumber(units)}</td>
                </tr>
              ))}</tbody>
            </table>
          ) : <p className="an-quiet">No recorded variant quantities for this product.</p>}
        </>
      ) : <p className="an-quiet">Variant figures appear when delivered product records are available.</p>}
    </section>
  );
}

export function AnalyticsFashion({ report }: { report: AnalyticsReport }) {
  return (
    <>
      <ProductPerformance products={report.products} itemCoverage={report.itemCoverage} />
      <div className="an-pair an-fashion">
        <CategoryPerformance categories={report.categories} />
        <VariantPerformance products={report.products} />
      </div>
    </>
  );
}

function StockRows({ title, rows }: { title: string; rows: readonly AnalyticsStockRow[] }) {
  return (
    <div className="an-stock-rows">
      <h3>{title}</h3>
      {rows.length ? (
        <table className="an-table an-stock">
          <caption className="visually-hidden">{title}</caption>
          <thead><tr><th scope="col">Product and variant</th><th scope="col">Quantity</th></tr></thead>
          <tbody>{rows.map((row) => (
            <tr key={`${row.productId}:${row.variantId ?? ''}`}>
              <th scope="row">{row.productName}<small>{row.label ?? (row.variantId ? 'Variant details unavailable' : 'Base product')}</small></th>
              <td>{row.quantity === null ? 'Unentered' : analyticsNumber(row.quantity)}</td>
            </tr>
          ))}</tbody>
        </table>
      ) : <p className="an-quiet">No rows in this stock state.</p>}
    </div>
  );
}

export function AnalyticsInventoryPanel({ inventory, generatedAt, assortment }: {
  inventory: AnalyticsInventory; generatedAt: string; assortment: AnalyticsReport['currentAssortment'];
}) {
  const { basePath } = useActiveStore();
  const headingId = useId();
  const outVariants = inventory.out.filter((row) => row.variantId !== null).length;
  const outBase = inventory.out.length - outVariants;
  return (
    <section className="an-panel an-inventory" data-testid="analytics-inventory" aria-labelledby={headingId}>
      <div className="an-panel__head">
        <div><h2 id={headingId}>Inventory now</h2><p>Current stock snapshot · <time dateTime={generatedAt}>{analyticsTimestamp(generatedAt)}</time></p></div>
        <ButtonLink to={`${basePath}/inventory`} variant="secondary" size="sm">Open Inventory <Icon name="arrowRight" size={16} /></ButtonLink>
      </div>
      <dl className="an-stock-summary">
        <div><dt>Known available units</dt><dd>{inventory.trackedRows === 0 ? 'Unavailable' : analyticsNumber(inventory.knownUnits)}</dd></div>
        <div><dt>Low-stock rows</dt><dd>{analyticsNumber(inventory.low.length)}</dd></div>
        <div><dt>Out-of-stock variants</dt><dd>{analyticsNumber(outVariants)}</dd></div>
        <div><dt>Unentered quantities</dt><dd>{analyticsNumber(inventory.unenteredRows)}</dd></div>
      </dl>
      {outBase > 0 && <p className="an-table-note">{analyticsNumber(outBase)} additional out-of-stock {outBase === 1 ? 'base product row' : 'base product rows'}.</p>}
      {assortment.withRecordedDeliveries !== null && (
        <p className="an-table-note"><strong>{analyticsNumber(assortment.withRecordedDeliveries)}</strong> currently listed products with recorded deliveries from the selected order dates.</p>
      )}
      <div className="an-pair an-inventory__rows">
        <StockRows title="Low stock" rows={inventory.low} />
        <StockRows title="Out of stock" rows={inventory.out} />
      </div>
    </section>
  );
}
