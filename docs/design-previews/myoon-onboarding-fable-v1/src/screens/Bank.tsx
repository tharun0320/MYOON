import { useState } from 'react';
import { OnboardingLayout, useStepForm } from '../components/OnboardingLayout';
import { Icon } from '../components/Icon';
import { Notice, Section, Status, TextField } from '../components/ui';
import { IFSC_PATTERN, SAMPLE_IFSC, digits, maskAccount } from '../state/draft';
import { usePreview } from '../state/PreviewContext';

export function BankScreen() {
  const { draft, sensitive, updateSensitive } = usePreview();
  const form = useStepForm(5);
  const [show, setShow] = useState(false);
  const bank = sensitive.bank;
  const set = (patch: Partial<typeof bank>) => updateSensitive({ bank: { ...bank, ...patch } });

  const ifscOk = IFSC_PATTERN.test(bank.ifsc);
  const synthetic = bank.ifsc === SAMPLE_IFSC;
  const matches = bank.account !== '' && bank.confirm !== '' && bank.account === bank.confirm;
  const expectedName = draft.gstRoute === 'gst' ? draft.legalName : draft.panName;

  const reveal = (
    <button type="button" className="iconbtn" onClick={() => setShow((s) => !s)} aria-pressed={show} aria-label={show ? 'Hide account numbers' : 'Show account numbers'}>
      <Icon name={show ? 'eyeOff' : 'eye'} size={20} />
    </button>
  );

  return (
    <OnboardingLayout
      step={5}
      wide
      title="Set up your future payouts"
      lede="Tell us where MYOON should send your earnings once your store is selling. Nothing is paid or tested now."
      errors={form.errors}
      summaryRef={form.summaryRef}
      onBack={form.back}
      onNext={() => void form.next()}
      busy={form.busy}
    >
      <div className="split">
        <div className="split__main stack">
          <Notice tone="preview" icon="shield" title="Use sample numbers here, not your real account">
            This is a design preview. Bank details stay in this page’s memory only: they are never sent, never written to the saved draft, and are cleared when you reload.
          </Notice>
          <div className="card">
            <Section title="Bank account">
              <div className="stack">
                <TextField
                  id="holder"
                  label="Account holder name"
                  autoComplete="off"
                  maxLength={120}
                  placeholder="As printed on your passbook or cheque"
                  hint={expectedName ? `Payout accounts usually need to be in the business name you gave: ${expectedName}.` : undefined}
                  value={bank.holder}
                  onChange={(v) => {
                    set({ holder: v });
                    form.clear('holder');
                  }}
                  error={form.errors.holder}
                />
                <div className="grid-2">
                  <TextField
                    id="account"
                    label="Account number"
                    type={show ? 'text' : 'password'}
                    inputMode="numeric"
                    autoComplete="off"
                    maxLength={18}
                    className="control__input control__input--id"
                    value={bank.account}
                    onChange={(v) => {
                      set({ account: digits(v).slice(0, 18) });
                      form.clear('account', 'confirm');
                    }}
                    error={form.errors.account}
                    trailing={reveal}
                  />
                  <TextField
                    id="confirm"
                    label="Confirm account number"
                    type={show ? 'text' : 'password'}
                    inputMode="numeric"
                    autoComplete="off"
                    maxLength={18}
                    className="control__input control__input--id"
                    value={bank.confirm}
                    onChange={(v) => {
                      set({ confirm: digits(v).slice(0, 18) });
                      form.clear('confirm');
                    }}
                    error={form.errors.confirm}
                    trailing={matches ? <Status tone="ok">Match</Status> : undefined}
                  />
                </div>
                <TextField
                  id="ifsc"
                  label="IFSC"
                  autoComplete="off"
                  autoCapitalize="characters"
                  spellCheck={false}
                  maxLength={11}
                  placeholder={SAMPLE_IFSC}
                  className="control__input control__input--id"
                  hint="The 11-character branch code on your cheque book."
                  value={bank.ifsc}
                  onChange={(v) => {
                    set({ ifsc: v.toUpperCase().replace(/[^0-9A-Z]/g, '').slice(0, 11) });
                    form.clear('ifsc');
                  }}
                  error={form.errors.ifsc}
                />

                <div className="bankcard" aria-live="polite">
                  <span className="bankcard__icon">
                    <Icon name="bank" size={22} />
                  </span>
                  <div className="bankcard__body">
                    <p className="bankcard__label">Bank and branch</p>
                    {!ifscOk ? (
                      <p className="bankcard__empty">Enter the IFSC and the bank and branch will be shown here for you to confirm.</p>
                    ) : synthetic ? (
                      <>
                        <p className="bankcard__name">MYOON Sample Bank</p>
                        <p className="bankcard__branch">Preview Branch, code {bank.ifsc.slice(5)}</p>
                      </>
                    ) : (
                      <>
                        <p className="bankcard__name">Bank code {bank.ifsc.slice(0, 4)}</p>
                        <p className="bankcard__branch">Branch code {bank.ifsc.slice(5)}. Names appear once the IFSC directory is connected.</p>
                      </>
                    )}
                    {bank.account.length >= 9 ? <p className="bankcard__acct">Account {maskAccount(bank.account)}</p> : null}
                  </div>
                  <Status tone={synthetic ? 'preview' : 'pending'}>{synthetic ? 'Sample data' : 'Not verified'}</Status>
                </div>
              </div>
            </Section>
          </div>
        </div>

        <aside className="split__aside stack">
          <div className="card card--quiet">
            <h2 className="section__title">How payouts will work</h2>
            <ol className="howto howto--compact">
              <li>
                <strong>A customer’s order is completed.</strong> The sale is recorded against your store.
              </li>
              <li>
                <strong>MYOON settles your earnings.</strong> Fees and the payout schedule are still to be finalized, and you’ll see them before you accept the agreement.
              </li>
              <li>
                <strong>Money reaches this account.</strong> Only after the account has been verified.
              </li>
            </ol>
          </div>
          <div className="card card--quiet">
            <h2 className="section__title">Verification status</h2>
            <ul className="statuslist">
              <li>
                <span>Account ownership</span>
                <Status tone="pending">Pending</Status>
              </li>
              <li>
                <span>Name match with business</span>
                <Status tone="pending">Pending</Status>
              </li>
            </ul>
            <p className="section__desc">Account checks need a banking partner integration. Until then every account is shown as unverified.</p>
          </div>
        </aside>
      </div>
    </OnboardingLayout>
  );
}
