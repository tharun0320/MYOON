import { useId, useState } from 'react';
import { useFieldArray, useFormContext, useWatch } from 'react-hook-form';
import { MAX_VARIANTS } from '@myoon/contracts';
import { Button } from '../../../shared/ui/Button';
import { TextField } from '../../../shared/ui/Field';
import type { ProductFormValues } from '../product-form';

const QUICK_SIZES = ['XS', 'S', 'M', 'L', 'XL', 'XXL'] as const;
const SUGGESTED_COLOURS = ['Indigo', 'Ivory', 'Mustard', 'Terracotta', 'Sage', 'Black'] as const;

interface VariantEditorProps {
  disabled: boolean;
  /** Approved products: stock on existing rows changes on the Inventory page, not here. */
  liveStockNote: boolean;
}

function skuToken(text: string, maxLen: number): string {
  return text
    .toUpperCase()
    .replace(/[^A-Z0-9]/g, '')
    .slice(0, maxLen);
}

/** Sizes, colours, SKU and stock. Each row is one sellable option. */
export function VariantEditor({ disabled, liveStockNote }: VariantEditorProps) {
  const { control, register, formState, setValue } = useFormContext<ProductFormValues>();
  const { fields, append, remove } = useFieldArray({ control, name: 'variants', keyName: 'key' });
  const hasVariants = useWatch({ control, name: 'hasVariants' });
  const variants = useWatch({ control, name: 'variants' });
  const productName = useWatch({ control, name: 'name' });
  const [quickColour, setQuickColour] = useState('');
  const [quickSizes, setQuickSizes] = useState<string[]>([]);
  const [matrixNote, setMatrixNote] = useState<string | null>(null);
  const ids = { yes: useId(), no: useId(), colour: useId() };
  const errors = formState.errors;
  const listError = errors.variants?.message ?? errors.variants?.root?.message;

  const parseColours = (raw: string): string[] => {
    const parts = raw
      .split(',')
      .map((part) => part.trim())
      .filter((part) => part !== '');
    return parts.length === 0 ? [''] : [...new Set(parts)];
  };

  const toggleSuggestedColour = (colour: string) => {
    const current = quickColour
      .split(',')
      .map((c) => c.trim())
      .filter(Boolean);
    const exists = current.some((c) => c.toLowerCase() === colour.toLowerCase());
    const next = exists ? current.filter((c) => c.toLowerCase() !== colour.toLowerCase()) : [...current, colour];
    setQuickColour(next.join(', '));
  };

  const addQuick = () => {
    setMatrixNote(null);
    const colours = parseColours(quickColour);
    const existing = new Set(variants.map((v) => `${v.sizeLabel.toLowerCase()}|${v.colorName.toLowerCase()}`));
    const pendingRows: ProductFormValues['variants'] = [];

    for (const colour of colours) {
      for (const size of quickSizes) {
        const key = `${size.toLowerCase()}|${colour.toLowerCase()}`;
        if (existing.has(key)) continue;
        if (fields.length + pendingRows.length >= MAX_VARIANTS) break;
        existing.add(key);
        pendingRows.push({
          variantId: null,
          sizeLabel: size,
          colorName: colour,
          sku: '',
          stock: '',
          stockLocked: false,
        });
      }
    }

    if (pendingRows.length > 0) {
      append(pendingRows);
      setQuickSizes([]);
    } else {
      setMatrixNote('All selected size and colour combinations are already in your table.');
    }
  };

  const autoFillSkus = () => {
    const words = productName
      .trim()
      .split(/\s+/)
      .filter(Boolean)
      .slice(0, 3)
      .map((w) => skuToken(w, 2))
      .join('');
    const stem = words !== '' ? words : 'PRD';
    const used = new Set(variants.map((v) => v.sku.trim().toUpperCase()).filter(Boolean));

    variants.forEach((row, index) => {
      if (row.sku.trim() !== '') return;
      const parts = [stem, skuToken(row.colorName, 4), skuToken(row.sizeLabel, 4)].filter(Boolean);
      const base = parts.join('-').slice(0, 36);
      let candidate = base;
      let suffix = index + 1;
      while (used.has(candidate.toUpperCase())) {
        candidate = `${base}-${String(suffix)}`;
        suffix += 1;
      }
      used.add(candidate.toUpperCase());
      setValue(`variants.${index}.sku`, candidate, { shouldDirty: true, shouldValidate: true });
    });
  };

  const activeColourTokens = new Set(
    quickColour
      .split(',')
      .map((c) => c.trim().toLowerCase())
      .filter(Boolean),
  );

  return (
    <fieldset className="variants" disabled={disabled}>
      <legend className="visually-hidden">Sizes, colours and stock</legend>
      <div className="choice" role="radiogroup" aria-label="Does this product come in sizes or colours?">
        <label className="choice__option" htmlFor={ids.yes}>
          <input
            id={ids.yes}
            type="radio"
            checked={hasVariants}
            onChange={() => {
              setValue('hasVariants', true, { shouldDirty: true });
            }}
          />
          Comes in sizes or colours
        </label>
        <label className="choice__option" htmlFor={ids.no}>
          <input
            id={ids.no}
            type="radio"
            checked={!hasVariants}
            onChange={() => {
              setValue('hasVariants', false, { shouldDirty: true });
            }}
          />
          One option only
        </label>
      </div>

      {liveStockNote ? (
        <p className="field__hint">Stock for sizes customers can already buy is changed on the Inventory page. New rows can include starting stock.</p>
      ) : null}

      {!hasVariants ? (
        <div className="form-grid form-grid--2">
          <TextField label="SKU" labelNote="your stock code" error={errors.baseSku?.message} {...register('baseSku')} />
          <TextField
            label="Stock quantity"
            inputMode="numeric"
            error={errors.baseStock?.message}
            readOnly={liveStockNote}
            hint={liveStockNote ? 'Change stock on the Inventory page.' : undefined}
            {...register('baseStock')}
          />
        </div>
      ) : (
        <>
          {listError !== undefined ? (
            <p className="field__error" id="variants-error">
              {listError}
            </p>
          ) : null}

          <div className="quick-add">
            <div className="quick-add__head">
              <div>
                <p className="field__label">Add several sizes in one colour</p>
                <p className="field__hint">Enter one colour or comma-separated colours (e.g. Indigo, Ivory), pick sizes, then add combinations.</p>
              </div>
              <span className="prd-muted prd-variant-count num">
                {fields.length} / {MAX_VARIANTS} options
              </span>
            </div>

            <div className="prd-colour-presets" role="group" aria-label="Common fashion colours">
              {SUGGESTED_COLOURS.map((colour) => {
                const on = activeColourTokens.has(colour.toLowerCase());
                return (
                  <button
                    key={colour}
                    type="button"
                    className={on ? 'prd-colour-pill is-on' : 'prd-colour-pill'}
                    aria-pressed={on}
                    onClick={() => {
                      toggleSuggestedColour(colour);
                    }}
                  >
                    {colour}
                  </button>
                );
              })}
            </div>

            <div className="quick-add__row">
              <label htmlFor={ids.colour} className="visually-hidden">
                Colour for the sizes
              </label>
              <input
                id={ids.colour}
                className="field__control"
                placeholder="Colour (optional, e.g. Indigo, Ivory)"
                value={quickColour}
                onChange={(event) => {
                  setQuickColour(event.target.value);
                }}
              />
              <div className="size-chips" role="group" aria-label="Sizes to add">
                {QUICK_SIZES.map((size) => {
                  const on = quickSizes.includes(size);
                  return (
                    <button
                      key={size}
                      type="button"
                      className={on ? 'size-chip is-on' : 'size-chip'}
                      aria-pressed={on}
                      onClick={() => {
                        setQuickSizes((current) => (on ? current.filter((s) => s !== size) : [...current, size]));
                      }}
                    >
                      {size}
                    </button>
                  );
                })}
              </div>
              <Button variant="secondary" size="sm" disabled={quickSizes.length === 0 || fields.length >= MAX_VARIANTS} onClick={addQuick}>
                Add sizes
              </Button>
            </div>
            {matrixNote !== null ? <p className="field__hint">{matrixNote}</p> : null}
          </div>

          {fields.length === 0 ? <p className="muted">No sizes or colours yet. Add combinations above or add a single row below.</p> : null}

          <ol className="variant-rows">
            {fields.map((field, index) => {
              const rowErrors = errors.variants?.[index];
              return (
                <li key={field.key} className="variant-row">
                  <p className="variant-row__title">Option {index + 1}</p>
                  <TextField label="Size" error={rowErrors?.sizeLabel?.message} placeholder="e.g. M or 32" {...register(`variants.${index}.sizeLabel`)} />
                  <TextField label="Colour" error={rowErrors?.colorName?.message} placeholder="e.g. Indigo" {...register(`variants.${index}.colorName`)} />
                  <TextField label="SKU" error={rowErrors?.sku?.message} placeholder="e.g. HCK-IND-M" {...register(`variants.${index}.sku`)} />
                  <TextField
                    label="Stock"
                    inputMode="numeric"
                    readOnly={field.stockLocked}
                    error={rowErrors?.stock?.message}
                    {...register(`variants.${index}.stock`)}
                  />
                  <Button
                    variant="ghost"
                    size="sm"
                    className="variant-row__remove"
                    aria-label={`Remove option ${String(index + 1)}`}
                    onClick={() => {
                      remove(index);
                    }}
                  >
                    Remove
                  </Button>
                </li>
              );
            })}
          </ol>

          <div className="variant-actions">
            <Button
              variant="secondary"
              size="sm"
              disabled={disabled || fields.length >= MAX_VARIANTS}
              onClick={() => {
                append({ variantId: null, sizeLabel: '', colorName: '', sku: '', stock: '', stockLocked: false });
              }}
            >
              Add a size or colour
            </Button>
            {fields.length > 0 && variants.some((v) => v.sku.trim() === '') ? (
              <Button variant="ghost" size="sm" onClick={autoFillSkus}>
                Auto-fill empty SKUs
              </Button>
            ) : null}
          </div>
          <p className="field__hint">
            Each variant stores size, colour, SKU and stock in the current catalog contract. Capture fabric, pattern or style in Product information below.
          </p>
        </>
      )}
    </fieldset>
  );
}
