import { useEffect, useId, useRef, useState } from 'react';
import { useFormContext, useWatch } from 'react-hook-form';
import {
  SIZE_GUIDE_TEMPLATES,
  convertMeasurement,
  formatMeasurement,
  productSizeLabels,
  syncSizeGuideRows,
  toCustomerSizeGuide,
  type CategoryOption,
  type SizeGuideBasis,
  type SizeGuideUnit,
} from '@myoon/contracts';
import { Button } from '../../../shared/ui/Button';
import { TextAreaField, TextField } from '../../../shared/ui/Field';
import { templateOfCategory, toSizeGuide, type ProductFormValues } from '../product-form';
import { SizeGuidePreview } from './SizeGuidePreview';

type GuideRows = ProductFormValues['sizeGuide']['rows'];

const UNIT_LABELS: Readonly<Record<SizeGuideUnit, string>> = { in: 'Inches', cm: 'Centimetres' };
const BASIS_LABELS: Readonly<Record<SizeGuideBasis, { label: string; hint: string }>> = {
  garment: { label: 'Garment measurements', hint: 'Measured on the product itself.' },
  body: { label: 'Body measurements', hint: 'The body each size is made to fit.' },
};

const blank = (text: string) => text.trim() === '';
const sameRows = (a: GuideRows, b: GuideRows) => JSON.stringify(a) === JSON.stringify(b);

interface SizeGuideEditorProps {
  disabled: boolean;
  categories: readonly CategoryOption[];
  /** False until the category list has loaded: until then the template is unknown and nothing is synced. */
  categoriesReady: boolean;
}

/**
 * Section D. One row per size the product offers (from the variants above),
 * one column per measurement its category asks for. Nothing is pre-filled.
 */
export function SizeGuideEditor({ disabled, categories, categoriesReady }: SizeGuideEditorProps) {
  const { control, register, setValue, getValues, formState } = useFormContext<ProductFormValues>();
  const categoryId = useWatch({ control, name: 'categoryId' });
  const hasVariants = useWatch({ control, name: 'hasVariants' });
  const variants = useWatch({ control, name: 'variants' });
  const guide = useWatch({ control, name: 'sizeGuide' });
  const [convertedFrom, setConvertedFrom] = useState<SizeGuideUnit | null>(null);
  // Unit changes convert from the values as last entered, never from converted values (no rounding drift).
  const conversionSource = useRef<{ unit: SizeGuideUnit; rows: GuideRows; hiddenRows: GuideRows } | null>(null);
  const ids = { unit: useId(), basis: useId() };

  const templateId = templateOfCategory(categories, categoryId);
  const template = templateId === null ? null : SIZE_GUIDE_TEMPLATES[templateId];
  const sizeLabels = productSizeLabels({ hasVariants, variants: variants.map((v) => ({ sizeLabel: v.sizeLabel })) });
  const sizesKey = sizeLabels.join('\u0000');

  // Rows entered for another category's template, kept for this visit so switching back restores them.
  const setAside = useRef(new Map<string, { rows: GuideRows; hiddenRows: GuideRows }>());

  // Keep the template and the rows in step with the category and the sizes above.
  useEffect(() => {
    if (!categoriesReady) return;
    let current = getValues('sizeGuide');
    const nextTemplate = templateId ?? '';
    if (current.templateId !== nextTemplate) {
      // A new category asks for different measurements: start it empty (no values carried across
      // templates), and keep the previous template's rows in case the seller switches back.
      if (current.templateId !== '') setAside.current.set(current.templateId, { rows: current.rows, hiddenRows: current.hiddenRows });
      const restored = setAside.current.get(nextTemplate) ?? { rows: [], hiddenRows: [] };
      setValue('sizeGuide.templateId', nextTemplate);
      setValue('sizeGuide.rows', restored.rows);
      setValue('sizeGuide.hiddenRows', restored.hiddenRows);
      current = getValues('sizeGuide');
    }
    if (template === null) return;
    const synced = syncSizeGuideRows(template.layout, current.rows, current.hiddenRows, sizesKey === '' ? [] : sizesKey.split('\u0000'), blank);
    if (!sameRows(synced.rows, current.rows)) setValue('sizeGuide.rows', synced.rows);
    if (!sameRows(synced.hiddenRows, current.hiddenRows)) setValue('sizeGuide.hiddenRows', synced.hiddenRows);
    conversionSource.current = null;
  }, [categoriesReady, templateId, template, sizesKey, getValues, setValue]);

  const changeUnit = (next: SizeGuideUnit) => {
    const current = getValues('sizeGuide');
    if (next === current.unit) return;
    const source = conversionSource.current ?? { unit: current.unit, rows: current.rows, hiddenRows: current.hiddenRows };
    conversionSource.current = source;
    const convert = (rows: GuideRows): GuideRows =>
      rows.map((row) => ({
        sizeLabel: row.sizeLabel,
        values: Object.fromEntries(
          Object.entries(row.values).map(([key, text]) => {
            const value = Number(text);
            return [key, blank(text) || !Number.isFinite(value) ? text : formatMeasurement(convertMeasurement(value, source.unit, next))];
          }),
        ),
      }));
    setValue('sizeGuide.rows', convert(source.rows), { shouldDirty: true, shouldValidate: true });
    setValue('sizeGuide.hiddenRows', convert(source.hiddenRows), { shouldDirty: true });
    setValue('sizeGuide.unit', next, { shouldDirty: true, shouldValidate: true });
    setConvertedFrom(next === source.unit ? null : source.unit);
  };

  const editedByHand = () => {
    conversionSource.current = null;
    setConvertedFrom(null);
  };

  const restoreSize = (label: string) => {
    setValue('hasVariants', true, { shouldDirty: true });
    setValue('variants', [...getValues('variants'), { variantId: null, sizeLabel: label, colorName: '', sku: '', stock: '', stockLocked: false }], { shouldDirty: true });
  };

  const discardHidden = (index: number) => {
    setValue(
      'sizeGuide.hiddenRows',
      getValues('sizeGuide.hiddenRows').filter((_, i) => i !== index),
      { shouldDirty: true },
    );
  };

  const errors = formState.errors.sizeGuide;
  const categoryName = categories.find((c) => c.id === categoryId)?.name ?? null;

  if (!categoriesReady) return <p className="muted">Loading the measurements for this category…</p>;
  if (categoryId === '') return <p className="muted">Choose a category in Basic information to see which measurements it needs.</p>;
  if (template === null) return <p className="muted">Size guides are not used for {categoryName ?? 'this category'}.</p>;

  const sizesLayout = template.layout === 'sizes';
  const hiddenList =
    guide.hiddenRows.length > 0 ? (
      <div className="sg-hidden">
        <p className="field__label">Removed sizes, not shown to customers</p>
        <p className="field__hint">These sizes are no longer on the product. Their measurements are kept until you discard them.</p>
        <ul>
          {guide.hiddenRows.map((row, index) => (
            <li key={row.sizeLabel ?? String(index)}>
              <span className="sg-hidden__label">{row.sizeLabel}</span>
              <span className="prd-sub num">
                {template.fields
                  .filter((field) => !blank(row.values[field.key] ?? ''))
                  .map((field) => `${field.label} ${row.values[field.key] ?? ''} ${guide.unit}`)
                  .join(' · ')}
              </span>
              <span className="sg-hidden__actions">
                <Button variant="ghost" size="sm" disabled={disabled} onClick={() => { restoreSize(row.sizeLabel ?? ''); }}>
                  Restore size {row.sizeLabel}
                </Button>
                <Button variant="ghost" size="sm" disabled={disabled} onClick={() => { discardHidden(index); }}>
                  Discard
                </Button>
              </span>
            </li>
          ))}
        </ul>
      </div>
    ) : null;

  if (sizesLayout && sizeLabels.length === 0) {
    return (
      <div className="sg-editor">
        <p className="muted">Not applicable yet: this product has no sizes. Add sizes in Product variants to create its {template.label.toLowerCase()} size chart.</p>
        {hiddenList}
      </div>
    );
  }

  const chart = toCustomerSizeGuide(toSizeGuide(getValues()), sizeLabels);
  const unitText = guide.unit;

  return (
    <fieldset className="sg-editor" disabled={disabled}>
      <legend className="visually-hidden">Size guide</legend>
      <p className="field__hint">
        {categoryName} uses the <strong>{template.label.toLowerCase()}</strong> {sizesLayout ? 'size chart' : 'dimensions'}. Enter the real measurements of this
        product or its brand’s published chart. Nothing is filled in for you, because sizes differ between brands.
        {sizesLayout ? '' : ' Dimensions are optional; if you add them, fill in every required one.'}
      </p>

      <div className="sg-options">
        <div className="choice" role="radiogroup" aria-labelledby={ids.unit}>
          <span id={ids.unit} className="field__label">
            Unit
          </span>
          {(['in', 'cm'] as const).map((unit) => (
            <label key={unit} className="choice__option">
              <input
                type="radio"
                name="sizeGuideUnit"
                checked={guide.unit === unit}
                onChange={() => {
                  changeUnit(unit);
                }}
              />
              {UNIT_LABELS[unit]}
            </label>
          ))}
        </div>
        <div className="choice" role="radiogroup" aria-labelledby={ids.basis}>
          <span id={ids.basis} className="field__label">
            Measured on
          </span>
          {(['garment', 'body'] as const).map((basis) => (
            <label key={basis} className="choice__option" title={BASIS_LABELS[basis].hint}>
              <input
                type="radio"
                name="sizeGuideBasis"
                checked={guide.basis === basis}
                onChange={() => {
                  setValue('sizeGuide.basis', basis, { shouldDirty: true });
                }}
              />
              {BASIS_LABELS[basis].label}
            </label>
          ))}
        </div>
      </div>
      <p className="field__hint">{BASIS_LABELS[guide.basis].hint}</p>
      {convertedFrom !== null ? (
        <p className="sg-converted" role="status">
          Converted from {UNIT_LABELS[convertedFrom].toLowerCase()} and rounded to one decimal place. Check the values before saving.
        </p>
      ) : null}

      <div className="sg-table-wrap">
        <table className="sg-table">
          <caption className="visually-hidden">Measurements in {UNIT_LABELS[guide.unit].toLowerCase()}. Columns marked * are required to submit.</caption>
          <thead>
            <tr>
              {sizesLayout ? <th scope="col">Size</th> : null}
              {template.fields.map((field) => (
                <th key={field.key} scope="col">
                  {field.label} ({unitText}){field.required ? <span aria-hidden="true"> *</span> : null}
                  {field.required ? <span className="visually-hidden"> required</span> : null}
                </th>
              ))}
            </tr>
          </thead>
          <tbody>
            {guide.rows.map((row, index) => {
              const rowErrors = errors?.rows?.[index]?.values;
              const needs = template.fields.some((field) => field.required && blank(row.values[field.key] ?? ''));
              const name = row.sizeLabel ?? 'Piece';
              return (
                <tr key={row.sizeLabel ?? 'piece'}>
                  {sizesLayout ? (
                    <th scope="row">
                      <span className="sg-size">{row.sizeLabel}</span>
                      {needs ? <span className="sg-needs">Needs measurements</span> : null}
                    </th>
                  ) : null}
                  {template.fields.map((field) => {
                    const message = rowErrors?.[field.key]?.message;
                    const errorId = `sg-${String(index)}-${field.key}-error`;
                    const input = register(`sizeGuide.rows.${index}.values.${field.key}`);
                    return (
                      <td key={field.key}>
                        <input
                          className="field__control sg-input num"
                          inputMode="decimal"
                          autoComplete="off"
                          aria-label={`${name} ${field.label.toLowerCase()} (${unitText})`}
                          aria-invalid={message !== undefined}
                          aria-describedby={message !== undefined ? errorId : undefined}
                          {...input}
                          onChange={(event) => {
                            editedByHand();
                            void input.onChange(event);
                          }}
                        />
                        {message !== undefined ? (
                          <span id={errorId} className="field__error sg-cell-error">
                            {message}
                          </span>
                        ) : null}
                      </td>
                    );
                  })}
                </tr>
              );
            })}
          </tbody>
        </table>
      </div>
      {typeof errors?.message === 'string' ? <p className="field__error">{errors.message}</p> : null}

      <details className="sg-howto">
        <summary>How to measure</summary>
        <dl>
          {template.fields.map((field) => (
            <div key={field.key}>
              <dt>{field.label}</dt>
              <dd>{field.howTo}</dd>
            </div>
          ))}
        </dl>
      </details>

      <div className="form-grid form-grid--2">
        <TextField
          label="Measured by"
          placeholder="e.g. Measured by our store"
          hint="Shown to customers as the source. Name the brand if you copy its published chart."
          error={errors?.source?.message}
          {...register('sizeGuide.source')}
        />
        <TextAreaField label="Fit note" labelNote="optional" rows={2} placeholder="e.g. Relaxed fit. Choose your usual size." error={errors?.note?.message} {...register('sizeGuide.note')} />
      </div>

      {hiddenList}

      <SizeGuidePreview chart={chart} />
      {chart === null ? <p className="field__hint">The chart appears here once every required measurement and “Measured by” are filled in.</p> : null}
    </fieldset>
  );
}
