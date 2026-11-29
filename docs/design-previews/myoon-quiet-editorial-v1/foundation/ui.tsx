/**
 * MYOON seller design foundation — React components over components.css.
 * No screen-specific logic lives here.
 */
import type { ButtonHTMLAttributes, InputHTMLAttributes, ReactNode } from 'react';

export function BrandMark({ role = 'Seller', inverse = false }: { role?: string; inverse?: boolean }) {
  return (
    <span className={inverse ? 'q-brand q-brand--inverse' : 'q-brand'}>
      <svg width="28" height="28" viewBox="0 0 32 32" aria-hidden="true" focusable="false">
        <rect width="32" height="32" rx="8" fill={inverse ? '#fff' : 'var(--color-brand)'} />
        <path d="M8 22.5V10l8 7 8-7v12.5" fill="none" stroke={inverse ? 'var(--color-brand)' : '#fff'} strokeWidth="2.6" strokeLinecap="round" strokeLinejoin="round" />
      </svg>
      <span className="q-brand__word">MYOON</span>
      <span className="q-brand__role">{role}</span>
    </span>
  );
}

export function CheckIcon({ size = 16 }: { size?: number }) {
  return (
    <svg width={size} height={size} viewBox="0 0 16 16" aria-hidden="true" focusable="false">
      <path d="M3 8.5l3.2 3.2L13 4.8" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" />
    </svg>
  );
}

function AlertIcon() {
  return (
    <svg width="16" height="16" viewBox="0 0 16 16" aria-hidden="true" focusable="false">
      <circle cx="8" cy="8" r="6.4" fill="none" stroke="currentColor" strokeWidth="1.5" />
      <path d="M8 4.6v4" stroke="currentColor" strokeWidth="1.6" strokeLinecap="round" />
      <circle cx="8" cy="11.1" r="0.9" fill="currentColor" />
    </svg>
  );
}

interface ButtonProps extends ButtonHTMLAttributes<HTMLButtonElement> {
  variant?: 'primary' | 'secondary';
  block?: boolean;
  /** Shows a spinner, keeps the button's colour and blocks a second press. */
  loading?: boolean;
  loadingLabel?: string;
}
export function Button({ variant = 'primary', block, loading = false, loadingLabel, children, className, disabled, type = 'button', ...rest }: ButtonProps) {
  const cls = ['q-btn', `q-btn--${variant}`, block ? 'q-btn--block' : '', className ?? ''].filter(Boolean).join(' ');
  return (
    <button {...rest} type={type} className={cls} disabled={disabled || loading} aria-busy={loading || undefined}>
      {loading ? <span className="q-spinner" aria-hidden="true" /> : null}
      <span>{loading && loadingLabel ? loadingLabel : children}</span>
    </button>
  );
}

export function LinkButton({ className, type = 'button', ...rest }: ButtonHTMLAttributes<HTMLButtonElement>) {
  return <button {...rest} type={type} className={['q-link', className ?? ''].filter(Boolean).join(' ')} />;
}

type TextFieldProps = Omit<InputHTMLAttributes<HTMLInputElement>, 'id' | 'onChange' | 'value' | 'prefix'> & {
  id: string;
  label: string;
  value: string;
  onChange: (value: string) => void;
  prefix?: ReactNode;
  hint?: ReactNode;
  error?: string | undefined;
  code?: boolean;
};
export function TextField({ id, label, value, onChange, prefix, hint, error, code, ...input }: TextFieldProps) {
  const described = [error ? `${id}-error` : '', hint ? `${id}-hint` : ''].filter(Boolean).join(' ') || undefined;
  return (
    <div className={error ? 'q-field q-field--error' : 'q-field'}>
      <label className="q-field__label" htmlFor={id}>
        {label}
      </label>
      <div className="q-control">
        {prefix ? (
          <span className="q-control__prefix" aria-hidden="true">
            {prefix}
          </span>
        ) : null}
        <input
          {...input}
          id={id}
          className={code ? 'q-control__input q-control__input--code' : 'q-control__input'}
          value={value}
          onChange={(e) => onChange(e.target.value)}
          aria-invalid={error ? true : undefined}
          aria-describedby={described}
        />
      </div>
      {error ? (
        <p className="q-field__error" id={`${id}-error`} role="alert">
          <AlertIcon />
          <span>{error}</span>
        </p>
      ) : null}
      {hint ? (
        <p className="q-field__hint" id={`${id}-hint`}>
          {hint}
        </p>
      ) : null}
    </div>
  );
}

/** An answer the person already gave, with either a way to change it or a confirmed state. */
export function SummaryRow({ label, value, action, state }: { label: string; value: string; action?: ReactNode; state?: string }) {
  return (
    <div className="q-summary">
      <p>
        <span className="q-summary__label">{label}</span>
        <span className="q-summary__value">{value}</span>
      </p>
      {state ? (
        <span className="q-summary__state">
          <CheckIcon />
          {state}
        </span>
      ) : null}
      {action}
    </div>
  );
}

/** Marks something that is simulated or not connected yet. */
export function Note({ children }: { children: ReactNode }) {
  return <p className="q-note">{children}</p>;
}
