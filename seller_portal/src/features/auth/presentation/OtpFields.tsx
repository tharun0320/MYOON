import { useState, type ReactNode } from 'react';
import { Icon } from '../../../shared/ui/Icon';
import { OTP_LENGTH } from '../domain/registration-repository';
import { digitsOnly } from './otp-format';

/** Shared by /register and /sign-in (moved unchanged from RegisterPage.tsx in Step 01B). */
export function FieldShell({ id, label, error, hint, children }: { id: string; label: string; error: string | undefined; hint?: string; children: ReactNode }) {
  return (
    <div className={error === undefined ? 'reg-field' : 'reg-field has-error'}>
      <label className="reg-field__label" htmlFor={id}>
        {label}
      </label>
      {children}
      {error !== undefined ? (
        <p className="reg-field__error" id={`${id}-error`} role="alert">
          <Icon name="alert" size={16} />
          <span>{error}</span>
        </p>
      ) : null}
      {hint !== undefined ? (
        <p className="reg-field__hint" id={`${id}-hint`}>
          {hint}
        </p>
      ) : null}
    </div>
  );
}

/** One real input (so autofill, paste and screen readers work) drawn as six boxes. */
export function OtpInput({
  id = 'reg-otp',
  name = 'otp',
  value,
  onChange,
  invalid,
  disabled,
}: {
  id?: string;
  name?: string;
  value: string;
  onChange: (next: string) => void;
  invalid: boolean;
  disabled: boolean;
}) {
  const [focused, setFocused] = useState(false);
  const active = Math.min(value.length, OTP_LENGTH - 1);
  return (
    <div className={`reg-otp${invalid ? ' is-invalid' : ''}`}>
      <input
        id={id}
        name={name}
        className="reg-otp__input"
        type="text"
        inputMode="numeric"
        pattern="[0-9]*"
        autoComplete="one-time-code"
        maxLength={OTP_LENGTH}
        value={value}
        disabled={disabled}
        aria-invalid={invalid || undefined}
        aria-describedby={invalid ? `${id}-error` : undefined}
        onChange={(event) => {
          onChange(digitsOnly(event.target.value).slice(0, OTP_LENGTH));
        }}
        onFocus={() => {
          setFocused(true);
        }}
        onBlur={() => {
          setFocused(false);
        }}
      />
      <div className="reg-otp__slots" aria-hidden="true">
        {Array.from({ length: OTP_LENGTH }, (_, index) => (
          <span key={index} className={focused && index === active ? 'reg-otp__slot is-active' : 'reg-otp__slot'}>
            {value[index] ?? ''}
          </span>
        ))}
      </div>
    </div>
  );
}
