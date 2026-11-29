import { OnboardingLayout, useStepForm } from '../components/OnboardingLayout';
import { ChoiceCard, Notice, Section, Status, TextField, ValidationMessage } from '../components/ui';
import { SAMPLE_GSTIN, gstinState, stateName, type GstRoute } from '../state/draft';
import { usePreview } from '../state/PreviewContext';

export function BusinessScreen() {
  const { draft, update } = usePreview();
  const form = useStepForm(2);
  const gst = gstinState(draft.gstin);
  const gstStateCode = draft.gstin.slice(0, 2);
  const decodedState = draft.gstin.length >= 2 ? stateName(gstStateCode) : '';

  const choose = (value: string) => {
    update({ gstRoute: value as GstRoute });
    form.setErrors({});
  };

  return (
    <OnboardingLayout
      step={2}
      title="Tell us about your business"
      lede="We need one tax identity for your business. Choose the route that fits and we’ll ask only for what it needs."
      errors={form.errors}
      focusIds={{ gstRoute: 'gstRoute-gst' }}
      summaryRef={form.summaryRef}
      onBack={form.back}
      onNext={() => void form.next()}
      busy={form.busy}
    >
      <div className="card">
        <fieldset className="choices">
          <legend className="choices__legend">Do you have a GSTIN?</legend>
          <div className="choices__grid">
            <ChoiceCard
              name="gstRoute"
              value="gst"
              checked={draft.gstRoute === 'gst'}
              onChange={choose}
              icon="doc"
              title="Yes, my business is GST-registered"
              description="Keep your 15-character GSTIN at hand."
              invalid={Boolean(form.errors.gstRoute)}
              describedBy={form.errors.gstRoute ? 'gstRoute-error' : undefined}
            />
            <ChoiceCard
              name="gstRoute"
              value="non_gst"
              checked={draft.gstRoute === 'non_gst'}
              onChange={choose}
              icon="store"
              title="No, my business is not GST-registered"
              description="You’ll continue with your PAN details."
              invalid={Boolean(form.errors.gstRoute)}
              describedBy={form.errors.gstRoute ? 'gstRoute-error' : undefined}
            />
          </div>
          {form.errors.gstRoute ? <ValidationMessage id="gstRoute-error">{form.errors.gstRoute}</ValidationMessage> : null}
        </fieldset>

        {draft.gstRoute === 'gst' ? (
          <div className="branch reveal" key="gst">
            <Section title="GST registration" description="Type the GSTIN exactly as it appears on your registration certificate.">
              <div className="stack">
                <TextField
                  id="gstin"
                  label="GSTIN"
                  autoComplete="off"
                  autoCapitalize="characters"
                  spellCheck={false}
                  maxLength={15}
                  placeholder={SAMPLE_GSTIN}
                  className="control__input control__input--id"
                  counter={`${draft.gstin.length}/15`}
                  value={draft.gstin}
                  onChange={(v) => {
                    update({ gstin: v.toUpperCase().replace(/[^0-9A-Z]/g, '').slice(0, 15) });
                    form.clear('gstin');
                  }}
                  error={form.errors.gstin}
                />

                <div className="checks" aria-live="polite">
                  <div className="checks__row">
                    <span className="checks__label">Format</span>
                    {gst === 'format_ok' ? (
                      <Status tone="ok">Format and check digit look right</Status>
                    ) : gst === 'bad_check' ? (
                      <Status tone="danger">Check digit does not match</Status>
                    ) : gst === 'bad_pattern' ? (
                      <Status tone="danger">Not a GSTIN pattern</Status>
                    ) : (
                      <Status tone="neutral">{gst === 'typing' ? `${15 - draft.gstin.length} more characters` : 'Waiting for your GSTIN'}</Status>
                    )}
                  </div>
                  <div className="checks__row">
                    <span className="checks__label">Verification</span>
                    <Status tone="pending">Verification pending</Status>
                  </div>
                  <p className="checks__note">A correct format does not mean the GSTIN is verified. MYOON checks registration after you submit.</p>
                </div>

                <div className="grid-2">
                  <TextField
                    id="legalName"
                    label="Legal business name"
                    autoComplete="organization"
                    placeholder="As on the GST certificate"
                    maxLength={200}
                    value={draft.legalName}
                    onChange={(v) => {
                      update({ legalName: v });
                      form.clear('legalName');
                    }}
                    error={form.errors.legalName}
                  />
                  <div className="field">
                    <div className="field__top">
                      <span className="field__label" id="gst-state-label">
                        State of registration
                      </span>
                    </div>
                    <p className="readout" aria-labelledby="gst-state-label">
                      {decodedState ? (
                        <>
                          {decodedState} <span className="readout__meta">code {gstStateCode}</span>
                        </>
                      ) : (
                        <span className="readout__empty">Read from the first two digits of the GSTIN</span>
                      )}
                    </p>
                    <p className="field__hint">Your boutique address must be in this state.</p>
                  </div>
                </div>
              </div>
            </Section>

            <Section title="How business verification works">
              <ol className="howto">
                <li>
                  <strong>You enter your GSTIN and legal name.</strong> We check the format straight away, as you type.
                </li>
                <li>
                  <strong>MYOON checks the registration after you submit.</strong> A connection to GST records is planned and is not live in this preview.
                </li>
                <li>
                  <strong>You carry on meanwhile.</strong> If something does not match, we ask you to correct only that detail.
                </li>
              </ol>
            </Section>
          </div>
        ) : null}

        {draft.gstRoute === 'non_gst' ? (
          <div className="branch reveal" key="non_gst">
            <Section
              title="PAN details"
              description="For businesses that are not registered for GST."
              aside={<Status tone="preview">Proposed requirement</Status>}
            >
              <div className="stack">
                <div className="grid-2">
                  <TextField
                    id="panName"
                    label="Name as per PAN"
                    autoComplete="name"
                    placeholder="Exactly as printed on the card"
                    maxLength={200}
                    value={draft.panName}
                    onChange={(v) => {
                      update({ panName: v });
                      form.clear('panName');
                    }}
                    error={form.errors.panName}
                  />
                  <TextField
                    id="pan"
                    label="PAN"
                    autoComplete="off"
                    autoCapitalize="characters"
                    spellCheck={false}
                    maxLength={10}
                    placeholder="ABCDE1234F"
                    className="control__input control__input--id"
                    value={draft.pan}
                    onChange={(v) => {
                      update({ pan: v.toUpperCase().replace(/[^0-9A-Z]/g, '').slice(0, 10) });
                      form.clear('pan');
                    }}
                    error={form.errors.pan}
                    hint="Format check only. PAN verification is not connected."
                  />
                </div>
                <TextField
                  id="enrolmentRef"
                  label="GST Enrolment ID"
                  optional
                  autoComplete="off"
                  spellCheck={false}
                  maxLength={20}
                  placeholder="If you already have one"
                  className="control__input control__input--id"
                  value={draft.enrolmentRef}
                  onChange={(v) => update({ enrolmentRef: v.toUpperCase().slice(0, 20) })}
                  hint="Add it only if the GST portal has already issued you one. MYOON does not create or look up Enrolment IDs."
                />
                <div className="checks">
                  <div className="checks__row">
                    <span className="checks__label">Verification</span>
                    <Status tone="pending">Verification pending</Status>
                  </div>
                </div>
              </div>
            </Section>
            <Notice tone="warn" title="Selling without a GSTIN">
              Whether you can sell on MYOON without GST registration, and where your orders can be delivered, depends on the GST rules that apply to unregistered sellers and on MYOON policy that is still being decided. We will confirm what applies to you before your store goes live.
            </Notice>
          </div>
        ) : null}

        {draft.gstRoute === '' ? <p className="branch__empty">Choose an option above to see what we need from you.</p> : null}
      </div>
    </OnboardingLayout>
  );
}
