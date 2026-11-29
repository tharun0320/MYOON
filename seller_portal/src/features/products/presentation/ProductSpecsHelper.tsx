import { useState } from 'react';
import { useFormContext } from 'react-hook-form';
import { Button } from '../../../shared/ui/Button';
import { SelectField, TextField } from '../../../shared/ui/Field';
import type { ProductFormValues } from '../product-form';

const GENDER_OPTIONS = [
  { value: '', label: 'Not specified' },
  { value: 'Women', label: 'Women' },
  { value: 'Men', label: 'Men' },
  { value: 'Unisex', label: 'Unisex' },
  { value: 'Kids', label: 'Kids' },
] as const;

/**
 * Fashion specification helper for fields not yet broken into dedicated SQL columns
 * (fabric, pattern/style, care instructions, gender/age group, country of origin).
 * Formats filled values cleanly into `description` so reviewers and shoppers see them today.
 */
export function ProductSpecsHelper({ disabled }: { disabled: boolean }) {
  const { getValues, setValue } = useFormContext<ProductFormValues>();
  const [material, setMaterial] = useState('');
  const [patternStyle, setPatternStyle] = useState('');
  const [care, setCare] = useState('');
  const [gender, setGender] = useState('');
  const [origin, setOrigin] = useState('');
  const [addedNote, setAddedNote] = useState<string | null>(null);

  const hasAnySpec = [material, patternStyle, care, gender, origin].some((v) => v.trim() !== '');

  const appendToDescription = () => {
    const lines = [
      material.trim() !== '' ? `Material & fabric: ${material.trim()}` : null,
      patternStyle.trim() !== '' ? `Pattern & style: ${patternStyle.trim()}` : null,
      care.trim() !== '' ? `Care instructions: ${care.trim()}` : null,
      gender.trim() !== '' ? `Gender / age group: ${gender.trim()}` : null,
      origin.trim() !== '' ? `Country of origin: ${origin.trim()}` : null,
    ].filter((line): line is string => line !== null);

    if (lines.length === 0) return;

    const current = getValues('description').trim();
    const block = lines.join('\n');
    const next = current === '' ? block : `${current}\n\n${block}`;
    if (next.length > 4000) {
      setAddedNote('Combined text exceeds the 4,000-character description limit. Trim some lines first.');
      return;
    }
    setValue('description', next, { shouldDirty: true, shouldValidate: true });
    setAddedNote(`Added ${String(lines.length)} specification line${lines.length === 1 ? '' : 's'} to Description above.`);
  };

  return (
    <fieldset className="prd-specs-helper" disabled={disabled}>
      <legend className="visually-hidden">Product specifications</legend>
      <p className="field__hint">
        Capture material, weave, care, and origin details here and insert them cleanly into the product description. Separate fields for these details are not available yet.
      </p>

      <div className="form-grid form-grid--2">
        <TextField
          label="Material / fabric"
          placeholder="e.g. 100% handloom cotton"
          value={material}
          onChange={(event) => {
            setMaterial(event.target.value);
            setAddedNote(null);
          }}
        />
        <TextField
          label="Pattern / style"
          placeholder="e.g. Hand block print, straight fit"
          value={patternStyle}
          onChange={(event) => {
            setPatternStyle(event.target.value);
            setAddedNote(null);
          }}
        />
        <TextField
          label="Care instructions"
          placeholder="e.g. Gentle cold hand wash separately"
          value={care}
          onChange={(event) => {
            setCare(event.target.value);
            setAddedNote(null);
          }}
        />
        <SelectField
          label="Gender / age group"
          options={GENDER_OPTIONS}
          value={gender}
          onChange={(event) => {
            setGender(event.target.value);
            setAddedNote(null);
          }}
        />
        <TextField
          label="Country of origin"
          placeholder="e.g. India"
          value={origin}
          onChange={(event) => {
            setOrigin(event.target.value);
            setAddedNote(null);
          }}
        />
      </div>

      <div className="prd-specs-helper__foot">
        <Button variant="secondary" size="sm" disabled={disabled || !hasAnySpec} onClick={appendToDescription}>
          Add details to description
        </Button>
        {addedNote !== null ? (
          <span className="prd-specs-helper__status" role="status">
            {addedNote}
          </span>
        ) : null}
      </div>
    </fieldset>
  );
}
