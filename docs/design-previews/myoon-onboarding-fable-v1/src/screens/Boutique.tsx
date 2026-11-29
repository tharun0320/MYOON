import { OnboardingLayout, useStepForm } from '../components/OnboardingLayout';
import { Icon } from '../components/Icon';
import { LOGO_TONES, Monogram, PhotoArt, Storefront } from '../components/Storefront';
import { Notice, Section, SelectField, Status, TextAreaField, TextField, ValidationMessage } from '../components/ui';
import { BUSINESS_TYPE_OPTIONS, DESCRIPTION_MIN, FASHION_GROUPS, groupLabel, type Draft } from '../state/draft';
import { usePreview } from '../state/PreviewContext';

/** How the boutique identity could look to a shopper in the MYOON customer app. */
export function BoutiquePreview({ draft }: { draft: Draft }) {
  const cover = draft.photos.find((p) => p !== null);
  const name = draft.storeName.trim();
  return (
    <aside className="preview" aria-label="Customer view preview">
      <div className="preview__bar">
        <p className="preview__heading">What customers will see</p>
        <Status tone="preview">Preview</Status>
      </div>
      <div className="storecard">
        <div className="storecard__cover">{cover !== undefined && cover !== null && cover % 3 !== 0 ? <PhotoArt kind={cover} /> : <Storefront name={draft.storeName} title="Sample storefront image with your boutique name on the sign" />}</div>
        <div className="storecard__body">
          <div className="storecard__logo">
            <Monogram name={draft.storeName} tone={draft.logoTone} size={64} />
          </div>
          <p className={name ? 'storecard__name' : 'storecard__name is-empty'}>{name || 'Your boutique name'}</p>
          <p className="storecard__speciality">{draft.speciality.trim() || 'What you’re known for'}</p>
          <ul className="storecard__tags" aria-label="Categories">
            {draft.fashionGroups.length > 0 ? draft.fashionGroups.map((g) => <li key={g}>{groupLabel(g)}</li>) : <li className="is-empty">Your categories</li>}
          </ul>
          <p className="storecard__desc">{draft.description.trim() || 'Your description appears here, so shoppers know what makes your boutique worth a visit.'}</p>
        </div>
      </div>
      <p className="preview__note">
        <Icon name="eye" size={16} />
        <span>Your boutique name, logo and description are public. Shoppers see them on your store page, in search and on their orders.</span>
      </p>
    </aside>
  );
}

export function BoutiqueScreen() {
  const { draft, update } = usePreview();
  const form = useStepForm(3);

  const toggleGroup = (id: string) => {
    const has = draft.fashionGroups.includes(id);
    update({ fashionGroups: has ? draft.fashionGroups.filter((g) => g !== id) : [...draft.fashionGroups, id] });
    form.clear('fashionGroups');
  };
  const setPhoto = (slot: number, value: number | null) => update({ photos: draft.photos.map((p, i) => (i === slot ? value : p)) });
  const descLength = draft.description.trim().length;

  return (
    <OnboardingLayout
      step={3}
      wide
      title="Let’s bring your boutique to life"
      lede="This is the part shoppers see. Use the name on your shopfront and describe what you sell in your own words."
      errors={form.errors}
      focusIds={{ fashionGroups: 'group-womenswear' }}
      summaryRef={form.summaryRef}
      onBack={form.back}
      onNext={() => void form.next()}
      busy={form.busy}
    >
      <div className="split split--stacked">
        <div className="card split__main">
          <Section title="Your boutique">
            <div className="stack">
              <TextField
                id="storeName"
                label="Boutique name"
                autoComplete="organization"
                maxLength={120}
                placeholder="The name on your shopfront"
                hint="Customers see this name. Choose the one they already know you by."
                value={draft.storeName}
                onChange={(v) => {
                  update({ storeName: v });
                  form.clear('storeName');
                }}
                error={form.errors.storeName}
              />
              <div className="grid-2">
                <TextField
                  id="ownerName"
                  label="Owner or main contact"
                  autoComplete="name"
                  maxLength={100}
                  placeholder="Full name"
                  hint="Not shown to customers."
                  value={draft.ownerName}
                  onChange={(v) => {
                    update({ ownerName: v });
                    form.clear('ownerName');
                  }}
                  error={form.errors.ownerName}
                />
                <SelectField
                  id="businessType"
                  label="Business type"
                  placeholder="Choose one"
                  options={BUSINESS_TYPE_OPTIONS}
                  value={draft.businessType}
                  onChange={(v) => {
                    update({ businessType: v });
                    form.clear('businessType');
                  }}
                  error={form.errors.businessType}
                />
              </div>
            </div>
          </Section>

          <Section title="What you sell">
            <div className="stack">
              <fieldset className={form.errors.fashionGroups ? 'chips has-error' : 'chips'}>
                <legend className="field__label">Fashion categories</legend>
                <p className="field__hint" id="groups-hint">
                  Choose every category you stock.
                </p>
                <div className="chips__list">
                  {FASHION_GROUPS.map((g) => {
                    const checked = draft.fashionGroups.includes(g.id);
                    return (
                      <label key={g.id} className={checked ? 'chip is-checked' : 'chip'} htmlFor={`group-${g.id}`}>
                        <input
                          type="checkbox"
                          id={`group-${g.id}`}
                          className="chip__input"
                          checked={checked}
                          onChange={() => toggleGroup(g.id)}
                          aria-describedby={form.errors.fashionGroups ? 'groups-error groups-hint' : 'groups-hint'}
                        />
                        <span className="chip__mark" aria-hidden="true">
                          <Icon name="check" size={14} />
                        </span>
                        {g.label}
                      </label>
                    );
                  })}
                </div>
                {form.errors.fashionGroups ? <ValidationMessage id="groups-error">{form.errors.fashionGroups}</ValidationMessage> : null}
              </fieldset>

              <TextField
                id="speciality"
                label="What you’re known for"
                optional
                maxLength={80}
                counter={`${draft.speciality.length}/80`}
                placeholder="Handloom sarees, tailored linen, sneakers"
                value={draft.speciality}
                onChange={(v) => update({ speciality: v })}
              />
              <TextAreaField
                id="description"
                label="Boutique description"
                rows={4}
                maxLength={2000}
                counter={descLength < DESCRIPTION_MIN ? `${descLength} of at least ${DESCRIPTION_MIN}` : `${descLength}/2000`}
                placeholder="Who you are, what you stock and what makes a visit worthwhile."
                value={draft.description}
                onChange={(v) => {
                  update({ description: v });
                  form.clear('description');
                }}
                error={form.errors.description}
              />
            </div>
          </Section>
        </div>

        <div className="split__aside">
          <BoutiquePreview draft={draft} />
        </div>

        <div className="card split__main">
          <Section title="Logo and storefront photos" description="Uploads are not connected in this preview, so these are sample images. You’ll add your own before the store goes live.">
            <div className="stack">
              <fieldset className="tones">
                <legend className="field__label">Logo placeholder</legend>
                <div className="tones__list">
                  {LOGO_TONES.map((t, i) => (
                    <label key={t.name} className={draft.logoTone === i ? 'tone is-checked' : 'tone'} htmlFor={`tone-${i}`}>
                      <input type="radio" name="logoTone" id={`tone-${i}`} className="tone__input" checked={draft.logoTone === i} onChange={() => update({ logoTone: i })} />
                      <Monogram name={draft.storeName} tone={i} size={48} />
                      <span className="sr-only">{t.name}</span>
                    </label>
                  ))}
                </div>
              </fieldset>

              <div className="field">
                <p className="field__label" id="photos-label">
                  Storefront photos
                </p>
                <p className="field__hint">One to three photos of your shopfront and interior. The first becomes your cover.</p>
                <ul className="photos" aria-labelledby="photos-label">
                  {draft.photos.map((p, i) => (
                    <li key={i} className={p === null ? 'photo' : 'photo is-filled'}>
                      {p === null ? (
                        <button type="button" className="photo__add" onClick={() => setPhoto(i, i)}>
                          <Icon name="plus" size={22} />
                          <span>Add sample photo {i + 1}</span>
                        </button>
                      ) : (
                        <>
                          <PhotoArt kind={p} />
                          {i === draft.photos.findIndex((x) => x !== null) ? <span className="photo__cover">Cover</span> : null}
                          <button type="button" className="photo__remove" onClick={() => setPhoto(i, null)} aria-label={`Remove sample photo ${i + 1}`}>
                            <Icon name="close" size={16} />
                          </button>
                        </>
                      )}
                    </li>
                  ))}
                </ul>
              </div>
              <Notice tone="preview" title="Sample images only">
                Nothing is uploaded from your device. Image upload and review need a storage integration that is not built yet.
              </Notice>
            </div>
          </Section>
        </div>
      </div>
    </OnboardingLayout>
  );
}
