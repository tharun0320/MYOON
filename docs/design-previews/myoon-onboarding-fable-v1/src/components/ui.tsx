import type { ButtonHTMLAttributes, InputHTMLAttributes, ReactNode, SelectHTMLAttributes, TextareaHTMLAttributes } from 'react';
import { Icon, type IconName } from './Icon';

/* ---------------------------------------------------------------- Button */

interface ButtonProps extends ButtonHTMLAttributes<HTMLButtonElement> {
  variant?: 'primary' | 'secondary' | 'ghost' | 'link';
  size?: 'md' | 'sm';
  loading?: boolean;
  icon?: IconName;
  block?: boolean;
}
export function Button({ variant = 'secondary', size = 'md', loading = false, icon, block, children, className, disabled, type, ...rest }: ButtonProps) {
  const cls = ['btn', `btn--${variant}`, size === 'sm' ? 'btn--sm' : '', block ? 'btn--block' : '', loading ? 'is-loading' : '', className ?? ''].filter(Boolean).join(' ');
  return (
    <button {...rest} type={type ?? 'button'} className={cls} disabled={disabled || loading} aria-busy={loading || undefined}>
      {loading ? <span className="spinner" aria-hidden="true" /> : icon ? <Icon name={icon} size={18} /> : null}
      <span>{children}</span>
    </button>
  );
}

/* ---------------------------------------------------------------- Validation message */

export function ValidationMessage({ id, children }: { id: string; children: ReactNode }) {
  return (
    <p className="field__error" id={id}>
      <Icon name="alert" size={16} />
      <span>{children}</span>
    </p>
  );
}

/* ---------------------------------------------------------------- Field group */

interface FieldShell {
  id: string;
  label: string;
  hint?: ReactNode;
  error?: string | undefined;
  optional?: boolean;
  counter?: string;
}
function describedBy({ id, hint, error }: FieldShell): string | undefined {
  return [hint ? `${id}-hint` : '', error ? `${id}-error` : ''].filter(Boolean).join(' ') || undefined;
}

export function FieldGroup({ shell, children }: { shell: FieldShell; children: ReactNode }) {
  const { id, label, hint, error, optional, counter } = shell;
  return (
    <div className={error ? 'field has-error' : 'field'}>
      <div className="field__top">
        <label className="field__label" htmlFor={id}>
          {label}
          {optional ? <span className="field__optional"> (optional)</span> : null}
        </label>
        {counter ? <span className="field__counter">{counter}</span> : null}
      </div>
      {children}
      {error ? <ValidationMessage id={`${id}-error`}>{error}</ValidationMessage> : null}
      {hint ? (
        <p className="field__hint" id={`${id}-hint`}>
          {hint}
        </p>
      ) : null}
    </div>
  );
}

type TextFieldProps = FieldShell &
  Omit<InputHTMLAttributes<HTMLInputElement>, 'id' | 'onChange' | 'value' | 'prefix'> & {
    value: string;
    onChange: (value: string) => void;
    prefix?: ReactNode;
    trailing?: ReactNode;
  };
export function TextField({ id, label, hint, error, optional, counter, value, onChange, prefix, trailing, ...input }: TextFieldProps) {
  const shell = { id, label, hint, error, optional, counter } as FieldShell;
  return (
    <FieldGroup shell={shell}>
      <div className="control">
        {prefix ? <span className="control__prefix">{prefix}</span> : null}
        <input
          {...input}
          id={id}
          className={input.className ?? 'control__input'}
          value={value}
          onChange={(e) => onChange(e.target.value)}
          aria-invalid={error ? true : undefined}
          aria-describedby={describedBy(shell)}
        />
        {trailing ? <span className="control__trailing">{trailing}</span> : null}
      </div>
    </FieldGroup>
  );
}

type SelectFieldProps = FieldShell &
  Omit<SelectHTMLAttributes<HTMLSelectElement>, 'id' | 'onChange' | 'value'> & {
    value: string;
    onChange: (value: string) => void;
    options: readonly { value: string; label: string }[];
    placeholder: string;
  };
export function SelectField({ id, label, hint, error, optional, value, onChange, options, placeholder, ...select }: SelectFieldProps) {
  const shell = { id, label, hint, error, optional } as FieldShell;
  return (
    <FieldGroup shell={shell}>
      <div className="control control--select">
        <select
          {...select}
          id={id}
          className="control__input"
          value={value}
          onChange={(e) => onChange(e.target.value)}
          aria-invalid={error ? true : undefined}
          aria-describedby={describedBy(shell)}
        >
          <option value="">{placeholder}</option>
          {options.map((o) => (
            <option key={o.value} value={o.value}>
              {o.label}
            </option>
          ))}
        </select>
        <span className="control__trailing control__trailing--passive">
          <Icon name="chevron" size={18} />
        </span>
      </div>
    </FieldGroup>
  );
}

type TextAreaFieldProps = FieldShell &
  Omit<TextareaHTMLAttributes<HTMLTextAreaElement>, 'id' | 'onChange' | 'value'> & { value: string; onChange: (value: string) => void };
export function TextAreaField({ id, label, hint, error, optional, counter, value, onChange, ...area }: TextAreaFieldProps) {
  const shell = { id, label, hint, error, optional, counter } as FieldShell;
  return (
    <FieldGroup shell={shell}>
      <textarea
        {...area}
        id={id}
        className="control control--area"
        value={value}
        onChange={(e) => onChange(e.target.value)}
        aria-invalid={error ? true : undefined}
        aria-describedby={describedBy(shell)}
      />
    </FieldGroup>
  );
}

/* ---------------------------------------------------------------- Choice card (radio) */

interface ChoiceCardProps {
  name: string;
  value: string;
  checked: boolean;
  onChange: (value: string) => void;
  title: string;
  description: string;
  icon: IconName;
  invalid?: boolean;
  describedBy?: string | undefined;
}
export function ChoiceCard({ name, value, checked, onChange, title, description, icon, invalid, describedBy: desc }: ChoiceCardProps) {
  const id = `${name}-${value}`;
  return (
    <label className={checked ? 'choice is-checked' : 'choice'} htmlFor={id}>
      <input
        className="choice__input"
        type="radio"
        id={id}
        name={name}
        value={value}
        checked={checked}
        onChange={() => onChange(value)}
        aria-invalid={invalid || undefined}
        aria-describedby={desc}
      />
      <span className="choice__icon">
        <Icon name={icon} size={22} />
      </span>
      <span className="choice__text">
        <span className="choice__title">{title}</span>
        <span className="choice__desc">{description}</span>
      </span>
      <span className="choice__mark" aria-hidden="true">
        <Icon name="check" size={14} />
      </span>
    </label>
  );
}

/* ---------------------------------------------------------------- Checkbox and switch */

export function Checkbox({ id, checked, onChange, children, error }: { id: string; checked: boolean; onChange: (v: boolean) => void; children: ReactNode; error?: string | undefined }) {
  return (
    <div className={error ? 'check has-error' : 'check'}>
      <label className="check__row" htmlFor={id}>
        <input
          id={id}
          type="checkbox"
          className="check__input"
          checked={checked}
          onChange={(e) => onChange(e.target.checked)}
          aria-invalid={error ? true : undefined}
          aria-describedby={error ? `${id}-error` : undefined}
        />
        <span className="check__box" aria-hidden="true">
          <Icon name="check" size={14} />
        </span>
        <span className="check__label">{children}</span>
      </label>
      {error ? <ValidationMessage id={`${id}-error`}>{error}</ValidationMessage> : null}
    </div>
  );
}

export function Switch({ id, checked, onChange, label }: { id: string; checked: boolean; onChange: (v: boolean) => void; label: string }) {
  return (
    <label className="switch" htmlFor={id}>
      <input id={id} type="checkbox" role="switch" className="switch__input" checked={checked} onChange={(e) => onChange(e.target.checked)} />
      <span className="switch__track" aria-hidden="true">
        <span className="switch__thumb" />
      </span>
      <span className="switch__label">{label}</span>
    </label>
  );
}

/* ---------------------------------------------------------------- Status indicator and notices */

export type Tone = 'pending' | 'ok' | 'neutral' | 'preview' | 'danger';
export function Status({ tone, children }: { tone: Tone; children: ReactNode }) {
  return (
    <span className={`status status--${tone}`}>
      <span className="status__dot" aria-hidden="true" />
      {children}
    </span>
  );
}

export function Notice({ tone = 'info', icon, title, children }: { tone?: 'info' | 'warn' | 'secure' | 'preview'; icon?: IconName; title?: string; children: ReactNode }) {
  const fallback: IconName = tone === 'warn' ? 'alert' : tone === 'secure' ? 'lock' : 'info';
  return (
    <div className={`notice notice--${tone}`}>
      <Icon name={icon ?? fallback} size={20} />
      <div className="notice__body">
        {title ? <p className="notice__title">{title}</p> : null}
        <div className="notice__text">{children}</div>
      </div>
    </div>
  );
}

/* ---------------------------------------------------------------- Section inside a card */

export function Section({ title, description, aside, children }: { title: string; description?: ReactNode; aside?: ReactNode; children: ReactNode }) {
  return (
    <section className="section">
      <div className="section__head">
        <div>
          <h2 className="section__title">{title}</h2>
          {description ? <p className="section__desc">{description}</p> : null}
        </div>
        {aside}
      </div>
      {children}
    </section>
  );
}
