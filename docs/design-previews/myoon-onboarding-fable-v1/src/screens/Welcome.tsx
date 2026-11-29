import { useRef, useState } from 'react';
import { ChecklistItem } from '../components/ChecklistItem';
import { Icon } from '../components/Icon';
import { OnboardingLayout } from '../components/OnboardingLayout';
import { Storefront } from '../components/Storefront';
import { Button, SelectField, Status, TextField } from '../components/ui';
import { FASHION_GROUPS, digits, groupLabel, maskMobile, summariseHours } from '../state/draft';
import { usePreview } from '../state/PreviewContext';

type TimelineState = 'done' | 'active' | 'waiting';
const TIMELINE: { title: string; detail: string; state: TimelineState }[] = [
  { title: 'Application submitted', detail: 'We have everything you entered.', state: 'done' },
  { title: 'Business and tax details', detail: 'Checked against your GSTIN or PAN. Not verified yet.', state: 'active' },
  { title: 'Store location', detail: 'MYOON confirms the address and map pin.', state: 'waiting' },
  { title: 'Bank account', detail: 'Checked before any payout is made.', state: 'waiting' },
  { title: 'Application decision', detail: 'You’ll hear by email and SMS. If something needs fixing, you correct only that item.', state: 'waiting' },
];
const STATE_LABEL: Record<TimelineState, string> = { done: 'Done', active: 'In review', waiting: 'Waiting' };

export function WelcomeScreen() {
  const { draft, sensitive, updateSensitive } = usePreview();
  const [openItem, setOpenItem] = useState<'product' | 'stock' | 'hours' | null>(null);
  const [errors, setErrors] = useState<Record<string, string>>({});
  const timeline = useRef<HTMLElement>(null);
  const product = sensitive.productDraft;
  const stock = sensitive.stockDraft;
  const submittedAt = draft.savedAt ? new Date(draft.savedAt) : new Date();
  const toggle = (item: 'product' | 'stock' | 'hours') => setOpenItem((o) => (o === item ? null : item));
  const doneCount = 1 + (product.saved ? 1 : 0) + (stock.saved ? 1 : 0);

  const saveProduct = () => {
    const e: Record<string, string> = {};
    if (product.name.trim() === '') e.productName = 'Give the product a name.';
    if (product.group === '') e.productGroup = 'Choose a category.';
    if (product.price === '' || Number(product.price) <= 0) e.productPrice = 'Enter a price above zero.';
    setErrors(e);
    if (Object.keys(e).length > 0) return;
    updateSensitive({ productDraft: { ...product, saved: true } });
    setOpenItem(null);
  };
  const saveStock = () => {
    if (stock.units === '') {
      setErrors({ stockUnits: 'Enter how many pieces you have.' });
      return;
    }
    setErrors({});
    updateSensitive({ stockDraft: { ...stock, saved: true } });
    setOpenItem(null);
  };

  return (
    <OnboardingLayout step={7} wide title="Welcome to MYOON" lede={`${draft.storeName || 'Your boutique'}’s application is in. Here is what happens next, and what you can get ready while we review it.`}>
      <section className="card hero-done">
        <div className="hero-done__art">
          <Storefront name={draft.storeName} doorLabel="Under review" />
        </div>
        <div className="hero-done__body">
          <Status tone="pending">Under review</Status>
          <h2 className="hero-done__title">Application submitted</h2>
          <p className="hero-done__text">
            Submitted on {submittedAt.toLocaleDateString('en-IN', { day: 'numeric', month: 'long' })} at {submittedAt.toLocaleTimeString('en-IN', { hour: 'numeric', minute: '2-digit' })}. We’ll write to {draft.email || 'your email'} and{' '}
            {maskMobile(draft.mobile) || 'your mobile'} when there is news.
          </p>
          <p className="hero-done__meta">Design preview: no application was sent, and review times are not decided yet.</p>
          <Button variant="secondary" size="sm" icon="clock" onClick={() => timeline.current?.focus()}>
            Track verification status
          </Button>
        </div>
      </section>

      <div className="donegrid">
        <div className="donecol">
        <section className="card" ref={timeline} tabIndex={-1} aria-labelledby="timeline-title">
          <h2 className="section__title" id="timeline-title">
            Verification timeline
          </h2>
          <ol className="timeline">
            {TIMELINE.map((t) => (
              <li key={t.title} className={`timeline__item is-${t.state}`}>
                <span className="timeline__dot" aria-hidden="true">
                  {t.state === 'done' ? <Icon name="check" size={14} /> : null}
                </span>
                <div>
                  <p className="timeline__title">
                    {t.title} <span className="timeline__state">{STATE_LABEL[t.state]}</span>
                  </p>
                  <p className="timeline__detail">{t.detail}</p>
                </div>
              </li>
            ))}
          </ol>
          <div className="afterwards">
            <p className="afterwards__title">Then, separately: store approval</p>
            <p className="afterwards__text">Approving your application creates your store, but it stays hidden. A second check of your store and its first products decides when shoppers can see it and order.</p>
          </div>
        </section>

        <section className="card card--quiet" aria-labelledby="locked-title">
          <h2 className="section__title" id="locked-title">
            What stays locked until approval
          </h2>
          <ul className="lockedlist">
            {[
              ['Becoming a store owner', 'Store membership is created only when MYOON approves the application.'],
              ['Publishing products', 'Drafts become visible only after the separate store approval.'],
              ['Taking orders', 'No orders, payments or payouts happen before your store is live.'],
            ].map(([title, text]) => (
              <li key={title}>
                <Icon name="lock" size={18} />
                <div>
                  <p className="lockedlist__title">{title}</p>
                  <p className="lockedlist__text">{text}</p>
                </div>
              </li>
            ))}
          </ul>
        </section>
        </div>
        <div className="donecol">
        <section className="card" aria-labelledby="checklist-title">
          <div className="section__head">
            <div>
              <h2 className="section__title" id="checklist-title">
                Get your store ready
              </h2>
              <p className="section__desc">{doneCount} of 4 done. Preparing your catalog during review is a proposed feature, shown here as a concept.</p>
            </div>
            <Status tone="preview">Design preview</Status>
          </div>
          <ul className="checklist">
            <ChecklistItem
              icon="tag"
              title="Add your first product"
              state={product.saved ? 'done' : 'ready'}
              stateLabel={product.saved ? 'Draft saved' : 'Draft setup'}
              description={product.saved ? `${product.name}, ${groupLabel(product.group)}, ₹${Number(product.price).toLocaleString('en-IN')}. A draft only: not published and not visible to shoppers.` : 'Start a draft of one piece you sell. Drafts stay private until your store is approved.'}
              requires="Saving a real draft needs store membership, which only approval can grant."
              actionLabel={product.saved ? 'Edit draft' : 'Start a draft'}
              onAction={() => toggle('product')}
              expanded={openItem === 'product'}
            >
              <div className="stack">
                <TextField id="productName" label="Product name" maxLength={120} placeholder="Kanchipuram silk saree, peacock blue" value={product.name} onChange={(v) => updateSensitive({ productDraft: { ...product, name: v, saved: false } })} error={errors.productName} />
                <div className="grid-2">
                  <SelectField id="productGroup" label="Category" placeholder="Choose one" options={FASHION_GROUPS.map((g) => ({ value: g.id, label: g.label }))} value={product.group} onChange={(v) => updateSensitive({ productDraft: { ...product, group: v, saved: false } })} error={errors.productGroup} />
                  <TextField id="productPrice" label="Selling price" prefix="₹" inputMode="numeric" maxLength={7} placeholder="4,500" value={product.price} onChange={(v) => updateSensitive({ productDraft: { ...product, price: digits(v), saved: false } })} error={errors.productPrice} />
                </div>
                <Button variant="primary" size="sm" onClick={saveProduct}>
                  Save draft in this preview
                </Button>
              </div>
            </ChecklistItem>

            <ChecklistItem
              icon="box"
              title="Configure inventory"
              state={stock.saved ? 'done' : product.saved ? 'ready' : 'locked'}
              stateLabel={stock.saved ? 'Stock noted' : product.saved ? 'Ready' : 'After your first product'}
              description={stock.saved ? `${stock.units} pieces noted for ${product.name}. Nothing is reserved or sold from this number.` : 'Tell us how many pieces you have, so shoppers never order what you cannot hand over.'}
              requires="Live stock counts need an approved store and the inventory service."
              actionLabel={stock.saved ? 'Change stock' : 'Set stock'}
              onAction={() => toggle('stock')}
              expanded={openItem === 'stock'}
            >
              <div className="stack">
                <TextField id="stockUnits" label="Pieces in stock" inputMode="numeric" maxLength={4} placeholder="12" value={stock.units} onChange={(v) => updateSensitive({ stockDraft: { units: digits(v), saved: false } })} error={errors.stockUnits} />
                <Button variant="primary" size="sm" onClick={saveStock}>
                  Save in this preview
                </Button>
              </div>
            </ChecklistItem>

            <ChecklistItem
              icon="clock"
              title="Complete store hours"
              state="done"
              stateLabel="From your application"
              description="Your weekly hours came across from the application."
              requires="Changing hours after you submit needs store-owner access, granted on approval."
              actionLabel={openItem === 'hours' ? 'Hide hours' : 'View hours'}
              onAction={() => toggle('hours')}
              expanded={openItem === 'hours'}
            >
              <ul className="hourslist">
                {summariseHours(draft.hours).map((h) => (
                  <li key={h.days}>
                    <span>{h.days}</span>
                    <span>{h.text}</span>
                  </li>
                ))}
              </ul>
            </ChecklistItem>

            <ChecklistItem
              icon="shield"
              title="Track verification status"
              state="ready"
              stateLabel="1 of 5 checks done"
              description="Follow each check in the timeline. We’ll flag anything you need to fix."
              requires="Live status needs the application review service and admin decisions."
              actionLabel="Go to timeline"
              onAction={() => timeline.current?.focus()}
            />
          </ul>
        </section>
        <section className="card card--quiet" aria-labelledby="next-title">
          <h2 className="section__title" id="next-title">
            Helpful next steps
          </h2>
          <ul className="nextsteps">
            <li>
              <strong>Photograph five of your best pieces.</strong> Daylight, a plain wall and the full garment in frame work well.
            </li>
            <li>
              <strong>Keep your documents close.</strong> {draft.gstRoute === 'gst' ? 'Your GST certificate' : 'Your PAN card'} and a cancelled cheque are the usual things a reviewer asks to see.
            </li>
            <li>
              <strong>Watch your phone and inbox.</strong> If a detail does not match, we’ll ask you to correct just that one.
            </li>
          </ul>
        </section>
        </div>
      </div>
    </OnboardingLayout>
  );
}
