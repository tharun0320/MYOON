import { useEffect, useRef, useState, type PointerEvent } from 'react';
import { useNavigate } from 'react-router';
import { OnboardingLayout, useStepForm } from '../components/OnboardingLayout';
import { ReviewSummary } from '../components/ReviewSummary';
import { Monogram } from '../components/Storefront';
import { Button, Checkbox, Section, Status, TextField, ValidationMessage } from '../components/ui';
import { STEPS, businessTypeLabel, fullAddress, groupLabel, maskAccount, maskMobile, stateName, summariseHours, validateStep, type Errors } from '../state/draft';
import { usePreview } from '../state/PreviewContext';

type Stroke = { x: number; y: number }[];

function SignaturePad({ strokes, onChange, invalid }: { strokes: Stroke[]; onChange: (s: Stroke[]) => void; invalid: boolean }) {
  const canvas = useRef<HTMLCanvasElement>(null);
  const drawing = useRef<Stroke | null>(null);

  const paint = (all: Stroke[]) => {
    const el = canvas.current;
    const ctx = el?.getContext('2d');
    if (!el || !ctx) return;
    const ratio = window.devicePixelRatio || 1;
    const { width, height } = el.getBoundingClientRect();
    if (el.width !== Math.round(width * ratio)) {
      el.width = Math.round(width * ratio);
      el.height = Math.round(height * ratio);
    }
    ctx.setTransform(ratio, 0, 0, ratio, 0, 0);
    ctx.clearRect(0, 0, width, height);
    ctx.strokeStyle = '#2A2459';
    ctx.lineWidth = 2.2;
    ctx.lineCap = 'round';
    ctx.lineJoin = 'round';
    for (const s of all) {
      ctx.beginPath();
      s.forEach((p, i) => (i === 0 ? ctx.moveTo(p.x * width, p.y * height) : ctx.lineTo(p.x * width, p.y * height)));
      ctx.stroke();
    }
  };

  useEffect(() => {
    paint(strokes);
    const onResize = () => paint(strokes);
    window.addEventListener('resize', onResize);
    return () => window.removeEventListener('resize', onResize);
  }, [strokes]);

  const point = (e: PointerEvent<HTMLCanvasElement>) => {
    const r = e.currentTarget.getBoundingClientRect();
    return { x: (e.clientX - r.left) / r.width, y: (e.clientY - r.top) / r.height };
  };

  return (
    <div className={invalid ? 'sigpad has-error' : 'sigpad'}>
      <canvas
        ref={canvas}
        id="signature-draw"
        className="sigpad__canvas"
        tabIndex={0}
        role="img"
        aria-label={strokes.length > 0 ? 'Your drawn signature' : 'Signature drawing area. Draw with a finger, pen or mouse. Keyboard users can type their name instead.'}
        onPointerDown={(e) => {
          e.currentTarget.setPointerCapture(e.pointerId);
          drawing.current = [point(e)];
        }}
        onPointerMove={(e) => {
          if (!drawing.current) return;
          drawing.current.push(point(e));
          paint([...strokes, drawing.current]);
        }}
        onPointerUp={() => {
          if (drawing.current && drawing.current.length > 1) onChange([...strokes, drawing.current]);
          drawing.current = null;
        }}
      />
      <span className="sigpad__line" aria-hidden="true" />
      {strokes.length === 0 ? <p className="sigpad__prompt">Sign here with your finger or mouse</p> : null}
      {strokes.length > 0 ? (
        <Button variant="link" size="sm" icon="undo" className="sigpad__clear" onClick={() => onChange([])}>
          Clear
        </Button>
      ) : null}
    </div>
  );
}

const TERMS = [
  { label: 'Commission on each sale', note: 'Charged on completed orders.' },
  { label: 'Payment handling fee', note: 'For online payments collected on your behalf.' },
  { label: 'Delivery charges', note: 'How delivery costs are shared between you, MYOON and the customer.' },
  { label: 'Payout schedule', note: 'How often your earnings are settled to your bank account.' },
];

export function ReviewScreen() {
  const { draft, sensitive, update, updateSensitive, save } = usePreview();
  const form = useStepForm(6);
  const navigate = useNavigate();
  const [submitting, setSubmitting] = useState(false);
  const go = (n: number) => () => void navigate(`/step/${n}`);

  const problems = [1, 2, 3, 4, 5].filter((n) => Object.keys(validateStep(n, draft, sensitive)).length > 0);
  const gst = draft.gstRoute === 'gst';
  const bank = sensitive.bank;

  const submit = async () => {
    const found: Errors = { ...validateStep(6, draft, sensitive) };
    for (const n of problems) found[`step${n}`] = `${STEPS[n - 1]?.title ?? 'A step'} still needs details${n === 5 ? '. Bank details are cleared when the page reloads' : ''}.`;
    form.setErrors(found);
    if (Object.keys(found).length > 0) {
      window.requestAnimationFrame(() => form.summaryRef.current?.focus());
      return;
    }
    setSubmitting(true);
    await new Promise((r) => window.setTimeout(r, 900));
    await save({ submitted: true, furthest: 7 });
    setSubmitting(false);
    void navigate('/step/7');
  };

  return (
    <OnboardingLayout
      step={6}
      wide
      title="You’re almost ready"
      lede="Check what you’ve told us, read the commercial terms and sign. You can still change anything before you submit."
      errors={form.errors}
      focusIds={{ agreement: 'agreement', signature: draft.signatureMode === 'type' ? 'signatureTyped' : 'signature-draw', step1: 'edit-1', step2: 'edit-2', step3: 'edit-3', step4: 'edit-4', step5: 'edit-5' }}
      summaryRef={form.summaryRef}
      onBack={form.back}
      onNext={() => void submit()}
      nextLabel="Submit application"
      busy={submitting}
      busyLabel="Submitting"
      actionNote="Preview only. Submitting here does not send an application to MYOON."
    >
      <div className="summaries">
        <ReviewSummary
          title="Your boutique"
          icon="store"
          onEdit={go(3)}
          editId="edit-3"
          incomplete={problems.includes(3)}
          rows={[
            {
              label: 'Boutique name',
              value: (
                <span className="summary__identity">
                  <Monogram name={draft.storeName} tone={draft.logoTone} size={32} />
                  {draft.storeName || '—'}
                </span>
              ),
            },
            { label: 'Owner or contact', value: draft.ownerName || '—' },
            { label: 'Categories', value: draft.fashionGroups.map(groupLabel).join(', ') || '—' },
            { label: 'Known for', value: draft.speciality || 'Not added' },
          ]}
        />
        <ReviewSummary
          title="Business and tax"
          icon="doc"
          onEdit={go(2)}
          editId="edit-2"
          incomplete={problems.includes(2)}
          rows={
            gst
              ? [
                  { label: 'GST registration', value: 'GST-registered' },
                  { label: 'GSTIN', value: <span className="mono-ish">{draft.gstin || '—'}</span> },
                  { label: 'Legal name', value: draft.legalName || '—' },
                  { label: 'Business type', value: businessTypeLabel(draft.businessType) || '—' },
                  { label: 'Verification', value: <Status tone="pending">Pending</Status> },
                ]
              : [
                  { label: 'GST registration', value: draft.gstRoute === 'non_gst' ? 'Not GST-registered' : '—' },
                  { label: 'Name as per PAN', value: draft.panName || '—' },
                  { label: 'PAN', value: draft.pan ? <span className="mono-ish">{`${draft.pan.slice(0, 2)}••••••${draft.pan.slice(-2)}`}</span> : '—' },
                  { label: 'Business type', value: businessTypeLabel(draft.businessType) || '—' },
                  { label: 'Verification', value: <Status tone="pending">Pending</Status> },
                ]
          }
        />
        <ReviewSummary
          title="Pickup and opening hours"
          icon="pin"
          onEdit={go(4)}
          editId="edit-4"
          incomplete={problems.includes(4)}
          rows={[
            { label: 'Address', value: fullAddress(draft) || '—' },
            { label: 'State', value: stateName(draft.stateCode) || '—' },
            { label: 'Order pickup', value: draft.pickupFromStore ? 'From this address' : 'Separate address, to be collected during review' },
            { label: 'Map pin', value: <Status tone="pending">{draft.pinPlaced ? 'Placed, not verified' : 'Not placed'}</Status> },
            {
              label: 'Opening hours',
              value: (
                <ul className="hourslist">
                  {summariseHours(draft.hours).map((h) => (
                    <li key={h.days}>
                      <span>{h.days}</span>
                      <span>{h.text}</span>
                    </li>
                  ))}
                </ul>
              ),
            },
          ]}
        />
        <ReviewSummary
          title="Account and payouts"
          icon="bank"
          onEdit={go(5)}
          editId="edit-5"
          incomplete={problems.includes(5) || problems.includes(1)}
          rows={[
            { label: 'Mobile', value: maskMobile(draft.mobile) || '—' },
            { label: 'Email', value: draft.email || '—' },
            { label: 'Account holder', value: bank.holder || '—' },
            { label: 'Account number', value: bank.account ? <span className="mono-ish">{maskAccount(bank.account)}</span> : 'Not entered' },
            { label: 'IFSC', value: bank.ifsc ? <span className="mono-ish">{bank.ifsc}</span> : '—' },
            { label: 'Bank verification', value: <Status tone="pending">Pending</Status> },
          ]}
        >
          {problems.includes(1) ? (
            <Button variant="link" size="sm" onClick={go(1)} id="edit-1">
              Finish your account details
            </Button>
          ) : null}
        </ReviewSummary>
      </div>

      <div className="card">
        <Section title="Commercial terms" description="MYOON has not set its fees yet. Nothing below is a rate or a commitment, and you will see final figures before any agreement binds you.">
          <ul className="terms">
            {TERMS.map((t) => (
              <li key={t.label} className="terms__row">
                <div>
                  <p className="terms__label">{t.label}</p>
                  <p className="terms__note">{t.note}</p>
                </div>
                <span className="terms__tbd">To be finalized</span>
              </li>
            ))}
          </ul>
        </Section>

        <Section title="Seller agreement" aside={<Status tone="preview">Draft outline</Status>}>
          <div className="agreement" tabIndex={0} role="region" aria-label="Seller agreement outline">
            <p>This outline shows what the MYOON Seller Agreement will cover. It is not the agreement and has no legal effect.</p>
            <ul>
              <li>What you may list, and the quality and authenticity standards for fashion goods.</li>
              <li>How orders, pickups, returns and cancellations are handled.</li>
              <li>Fees, taxes and settlements, once the commercial terms above are final.</li>
              <li>How MYOON verifies your business, and what happens if details change.</li>
              <li>How either side can pause or end the arrangement.</li>
            </ul>
          </div>
          <div className="stack">
            <Checkbox
              id="agreement"
              checked={draft.agreementAccepted}
              onChange={(v) => {
                update({ agreementAccepted: v });
                form.clear('agreement');
              }}
              error={form.errors.agreement}
            >
              I confirm the details in this application are correct, and I understand the final Seller Agreement and fees will be shared for my acceptance before my store goes live.
            </Checkbox>

            <div className="signature">
              <div className="signature__head">
                <p className="field__label" id="sig-label">
                  Your signature
                </p>
                <div className="segmented" role="radiogroup" aria-labelledby="sig-label">
                  {(['type', 'draw'] as const).map((m) => (
                    <label key={m} className={draft.signatureMode === m ? 'segmented__opt is-checked' : 'segmented__opt'} htmlFor={`sig-${m}`}>
                      <input
                        type="radio"
                        name="signatureMode"
                        id={`sig-${m}`}
                        className="segmented__input"
                        checked={draft.signatureMode === m}
                        onChange={() => {
                          update({ signatureMode: m });
                          form.clear('signature');
                        }}
                      />
                      {m === 'type' ? 'Type it' : 'Draw it'}
                    </label>
                  ))}
                </div>
              </div>

              {draft.signatureMode === 'type' ? (
                <div className="signature__typed reveal" key="type">
                  <TextField
                    id="signatureTyped"
                    label="Full name"
                    autoComplete="name"
                    maxLength={100}
                    placeholder={draft.ownerName || 'Your full name'}
                    value={draft.signatureTyped}
                    onChange={(v) => {
                      update({ signatureTyped: v });
                      form.clear('signature');
                    }}
                    error={form.errors.signature}
                  />
                  <div className="signature__render" aria-hidden="true">
                    <span className={draft.signatureTyped ? 'signature__ink' : 'signature__ink is-empty'}>{draft.signatureTyped || 'Your signature'}</span>
                  </div>
                </div>
              ) : (
                <div className="reveal" key="draw">
                  <SignaturePad
                    strokes={sensitive.strokes}
                    invalid={Boolean(form.errors.signature)}
                    onChange={(strokes) => {
                      updateSensitive({ strokes });
                      form.clear('signature');
                    }}
                  />
                  {form.errors.signature ? <ValidationMessage id="signature-error">{form.errors.signature}</ValidationMessage> : null}
                </div>
              )}
              <p className="field__hint">A signature concept only. Legally valid e-signing needs a provider integration.</p>
            </div>
          </div>
        </Section>
      </div>
    </OnboardingLayout>
  );
}
