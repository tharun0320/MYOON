import { useEffect, useRef, type KeyboardEvent, type MouseEvent } from 'react';
import { OnboardingLayout, useStepForm } from '../components/OnboardingLayout';
import { Icon } from '../components/Icon';
import { Button, Checkbox, Section, SelectField, Status, Switch, TextField, ValidationMessage } from '../components/ui';
import { GST_STATES, STORE_ADDRESS_MAX, WEEKDAYS, digits, fullAddress, gstinState, isOvernight, minutes, stateName, to12h, type DayHours, type Draft, type Interval } from '../state/draft';
import { usePreview } from '../state/PreviewContext';

/* ---------------------------------------------------------------- Map pin concept */

function MapPicker({ draft, onMove, invalid }: { draft: Draft; onMove: (pin: { x: number; y: number }) => void; invalid: boolean }) {
  const box = useRef<HTMLDivElement>(null);
  const clamp = (v: number) => Math.min(94, Math.max(6, v));

  const place = (e: MouseEvent<HTMLDivElement>) => {
    const rect = box.current?.getBoundingClientRect();
    if (!rect) return;
    onMove({ x: clamp(((e.clientX - rect.left) / rect.width) * 100), y: clamp(((e.clientY - rect.top) / rect.height) * 100) });
  };
  const nudge = (e: KeyboardEvent<HTMLButtonElement>) => {
    const step = e.shiftKey ? 6 : 2;
    const delta: Record<string, [number, number]> = { ArrowLeft: [-step, 0], ArrowRight: [step, 0], ArrowUp: [0, -step], ArrowDown: [0, step] };
    const d = delta[e.key];
    if (!d) return;
    e.preventDefault();
    onMove({ x: clamp(draft.pin.x + d[0]), y: clamp(draft.pin.y + d[1]) });
  };

  return (
    <div className={invalid ? 'map has-error' : 'map'}>
      {/* The map surface is a pointer convenience; the pin button carries the keyboard interaction. */}
      <div className="map__surface" ref={box} onClick={place}>
        <svg className="map__art" viewBox="0 0 400 300" preserveAspectRatio="xMidYMid slice" aria-hidden="true">
          <rect width="400" height="300" fill="#E6EAF6" />
          <rect x="250" y="24" width="120" height="84" rx="10" fill="#DCF3F3" />
          <ellipse cx="96" cy="212" rx="58" ry="40" fill="#B7B9E6" opacity="0.5" />
          <g stroke="#FFFFFF" strokeLinecap="round" fill="none">
            <path d="M-10 136 C 90 120, 200 150, 410 118" strokeWidth="16" />
            <path d="M206 -10 C 196 90, 226 190, 214 310" strokeWidth="14" />
            <path d="M-10 52h220M214 232h200M70 -10v130M320 118v200M130 136v40M-10 176h70" strokeWidth="8" />
            <path d="M250 150l80 60M118 268h96" strokeWidth="6" />
          </g>
          <g fill="#F8F8FC">
            <rect x="18" y="66" width="38" height="46" rx="5" />
            <rect x="86" y="66" width="104" height="46" rx="5" />
            <rect x="232" y="158" width="72" height="56" rx="5" />
            <rect x="338" y="140" width="50" height="74" rx="5" />
            <rect x="232" y="250" width="72" height="40" rx="5" />
            <rect x="148" y="160" width="48" height="44" rx="5" />
            <rect x="18" y="10" width="38" height="30" rx="5" />
            <rect x="86" y="10" width="104" height="30" rx="5" />
          </g>
        </svg>
        <button
          type="button"
          id="pin"
          className={draft.pinPlaced ? 'map__pin is-placed' : 'map__pin'}
          style={{ left: `${draft.pin.x}%`, top: `${draft.pin.y}%` }}
          onClick={(e) => {
            e.stopPropagation();
            onMove(draft.pin);
          }}
          onKeyDown={nudge}
          aria-label={draft.pinPlaced ? 'Boutique pin, placed. Use the arrow keys to move it.' : 'Boutique pin, not placed. Press Enter to place it here, or use the arrow keys to move it.'}
          aria-describedby="pin-help"
        >
          <svg width="40" height="50" viewBox="0 0 40 50" aria-hidden="true">
            <path d="M20 49S37 32.500 37 19A17 17 0 003 19c0 13.500 17 30 17 30z" fill="#433B88" stroke="#FFFFFF" strokeWidth="2.500" />
            <path d="M12.500 21.500V14l7.500 6 7.500-6v7.500" fill="none" stroke="#F8F8FC" strokeWidth="2.400" strokeLinecap="round" strokeLinejoin="round" />
          </svg>
        </button>
        {!draft.pinPlaced ? <p className="map__prompt">Tap the map where your entrance is</p> : null}
        <span className="map__tag">Illustrative map</span>
      </div>
      <div className="map__foot">
        {draft.pinPlaced ? <Status tone="pending">Pin placed, not verified</Status> : <Status tone="neutral">No pin yet</Status>}
        <p className="map__help" id="pin-help">
          This is a concept map, not real streets. MYOON confirms your exact location during review.
        </p>
      </div>
    </div>
  );
}

/* ---------------------------------------------------------------- Weekly hours */

function WeekChart({ hours }: { hours: DayHours[] }) {
  // Each day gets a 24-hour track. An overnight interval paints to midnight on its own day
  // and continues, hatched, at the start of the following day.
  const rows = hours.map((d) => ({ day: d.isoWeekday, bars: [] as { from: number; to: number; spill: boolean }[] }));
  for (const d of hours) {
    if (!d.open) continue;
    for (const i of d.intervals) {
      const o = minutes(i.opensAt);
      const c = minutes(i.closesAt);
      if (o === c) continue;
      if (c > o) rows[d.isoWeekday - 1]?.bars.push({ from: o, to: c, spill: false });
      else {
        rows[d.isoWeekday - 1]?.bars.push({ from: o, to: 1440, spill: false });
        if (c > 0) rows[d.isoWeekday % 7]?.bars.push({ from: 0, to: c, spill: true });
      }
    }
  }
  return (
    <div className="weekchart" role="img" aria-label="Chart of your weekly opening hours">
      <div className="weekchart__scale" aria-hidden="true">
        <span />
        <div className="weekchart__ticks">
          {['12 am', '6 am', '12 pm', '6 pm', '12 am'].map((t, i) => (
            <span key={i}>{t}</span>
          ))}
        </div>
      </div>
      {rows.map((r) => (
        <div className="weekchart__row" key={r.day}>
          <span className="weekchart__day">{(WEEKDAYS[r.day - 1] ?? '').slice(0, 3)}</span>
          <div className="weekchart__track">
            {r.bars.map((b, i) => (
              <span key={i} className={b.spill ? 'weekchart__bar is-spill' : 'weekchart__bar'} style={{ left: `${(b.from / 1440) * 100}%`, width: `${((b.to - b.from) / 1440) * 100}%` }} />
            ))}
          </div>
        </div>
      ))}
      <p className="weekchart__legend" aria-hidden="true">
        <span className="weekchart__key" /> Open
        <span className="weekchart__key is-spill" /> Continues past midnight
      </p>
    </div>
  );
}

function HoursEditor({ hours, onChange }: { hours: DayHours[]; onChange: (next: DayHours[]) => void }) {
  const setDay = (day: number, patch: Partial<DayHours>) => onChange(hours.map((d) => (d.isoWeekday === day ? { ...d, ...patch } : d)));
  const setInterval = (d: DayHours, index: number, patch: Partial<Interval>) => setDay(d.isoWeekday, { intervals: d.intervals.map((iv, i) => (i === index ? { ...iv, ...patch } : iv)) });
  const addButton = (d: DayHours) =>
    d.open && d.intervals.length < 3 ? (
      <Button variant="link" size="sm" icon="plus" className="hours__add" onClick={() => setDay(d.isoWeekday, { intervals: [...d.intervals, d.intervals.length === 0 ? { opensAt: '10:00', closesAt: '21:00' } : { opensAt: '17:00', closesAt: '21:00' }] })}>
        {d.intervals.length === 0 ? 'Add hours' : 'Add a period'}
        <span className="sr-only"> on {WEEKDAYS[d.isoWeekday - 1]}</span>
      </Button>
    ) : null;
  const firstOpen = hours.find((d) => d.open && d.intervals.length > 0);

  return (
    <div className="hours" id="hours" tabIndex={-1}>
      <ul className="hours__list">
        {hours.map((d) => {
          const name = WEEKDAYS[d.isoWeekday - 1] ?? '';
          return (
            <li key={d.isoWeekday} className={d.open ? 'hours__day' : 'hours__day is-closed'}>
              <div className="hours__toggle">
                <Switch
                  id={`open-${d.isoWeekday}`}
                  checked={d.open}
                  label={name}
                  onChange={(v) => setDay(d.isoWeekday, { open: v, intervals: v && d.intervals.length === 0 ? [{ opensAt: '10:00', closesAt: '21:00' }] : d.intervals })}
                />
              </div>
              <div className="hours__intervals">
                {!d.open ? <p className="hours__closed">Closed</p> : null}
                {d.open
                  ? d.intervals.map((iv, i) => (
                      <div className="hours__interval" key={i}>
                        <input type="time" className="hours__time" value={iv.opensAt} aria-label={`${name}, opens at${d.intervals.length > 1 ? `, period ${i + 1}` : ''}`} onChange={(e) => setInterval(d, i, { opensAt: e.target.value })} />
                        <span className="hours__to">to</span>
                        <input type="time" className="hours__time" value={iv.closesAt} aria-label={`${name}, closes at${d.intervals.length > 1 ? `, period ${i + 1}` : ''}`} onChange={(e) => setInterval(d, i, { closesAt: e.target.value })} />
                        <button type="button" className="iconbtn" aria-label={`Remove ${name} ${to12h(iv.opensAt)} to ${to12h(iv.closesAt)}`} onClick={() => setDay(d.isoWeekday, { intervals: d.intervals.filter((_, x) => x !== i) })}>
                          <Icon name="close" size={18} />
                        </button>
                        {i === d.intervals.length - 1 ? addButton(d) : null}
                        {isOvernight(iv) ? (
                          <span className="hours__overnight">
                            <Icon name="clock" size={14} /> Closes {to12h(iv.closesAt)} the next day
                          </span>
                        ) : null}
                      </div>
                    ))
                  : null}
                {d.open && d.intervals.length === 0 ? addButton(d) : null}
              </div>
            </li>
          );
        })}
      </ul>
      {firstOpen ? (
        <Button variant="secondary" size="sm" onClick={() => onChange(hours.map((d) => (d.open ? { ...d, intervals: firstOpen.intervals.map((iv) => ({ ...iv })) } : d)))}>
          Use {WEEKDAYS[firstOpen.isoWeekday - 1]}’s hours for every open day
        </Button>
      ) : null}
    </div>
  );
}

/* ---------------------------------------------------------------- Screen */

export function LocationScreen() {
  const { draft, update } = usePreview();
  const form = useStepForm(4);
  const gstLocked = draft.gstRoute === 'gst' && gstinState(draft.gstin) === 'format_ok';
  const gstCode = draft.gstin.slice(0, 2);

  // The GSTIN fixes the state (same-state rule from the existing contracts).
  useEffect(() => {
    if (gstLocked && draft.stateCode !== gstCode) update({ stateCode: gstCode });
  }, [gstLocked, gstCode, draft.stateCode, update]);

  const address = fullAddress(draft);
  const over = address.length > STORE_ADDRESS_MAX;

  return (
    <OnboardingLayout
      step={4}
      wide
      title="Where can customers find your boutique?"
      lede="MYOON shows your boutique to shoppers nearby, so the address and hours need to match your real shopfront."
      errors={form.errors}
      focusIds={{ pin: 'pin', hours: 'hours' }}
      summaryRef={form.summaryRef}
      onBack={form.back}
      onNext={() => void form.next()}
      busy={form.busy}
    >
      <div className="split split--map">
        <div className="card split__main">
          <Section title="Store address">
            <div className="stack">
              <TextField
                id="addressLine1"
                label="Shop number, building and street"
                autoComplete="address-line1"
                maxLength={200}
                placeholder="14 Kutchery Road, Mylapore"
                value={draft.addressLine1}
                onChange={(v) => {
                  update({ addressLine1: v });
                  form.clear('addressLine1');
                }}
                error={form.errors.addressLine1}
              />
              <TextField
                id="landmark"
                label="Floor or landmark"
                optional
                autoComplete="address-line2"
                maxLength={200}
                placeholder="Ground floor, opposite the temple tank"
                hint="Helps customers and delivery partners find the entrance."
                value={draft.landmark}
                onChange={(v) => {
                  update({ landmark: v });
                  form.clear('addressLine1');
                }}
              />
              <div className="grid-2">
                <TextField
                  id="city"
                  label="City"
                  autoComplete="address-level2"
                  maxLength={100}
                  value={draft.city}
                  onChange={(v) => {
                    update({ city: v });
                    form.clear('city');
                  }}
                  error={form.errors.city}
                />
                <TextField
                  id="postalCode"
                  label="PIN code"
                  inputMode="numeric"
                  autoComplete="postal-code"
                  maxLength={6}
                  placeholder="600004"
                  value={draft.postalCode}
                  onChange={(v) => {
                    update({ postalCode: digits(v).slice(0, 6) });
                    form.clear('postalCode');
                  }}
                  error={form.errors.postalCode}
                />
              </div>
              <SelectField
                id="stateCode"
                label="State"
                placeholder="Choose a state"
                options={GST_STATES.map((s) => ({ value: s.code, label: s.name }))}
                value={gstLocked ? gstCode : draft.stateCode}
                disabled={gstLocked}
                onChange={(v) => {
                  update({ stateCode: v });
                  form.clear('stateCode');
                }}
                error={form.errors.stateCode}
                hint={gstLocked ? `Set from your GSTIN, which is registered in ${stateName(gstCode)}.` : undefined}
              />

              <div className={over ? 'addresscard is-over' : 'addresscard'}>
                <div className="addresscard__top">
                  <p className="addresscard__label">Address as customers will read it</p>
                  <span className="addresscard__count">
                    {address.length}/{STORE_ADDRESS_MAX}
                  </span>
                </div>
                <p className={address ? 'addresscard__text' : 'addresscard__text is-empty'}>{address || 'Your address appears here as you type.'}</p>
              </div>

              <Checkbox id="pickupFromStore" checked={draft.pickupFromStore} onChange={(v) => update({ pickupFromStore: v })}>
                Orders are picked up from this address
                <span className="check__sub">
                  {draft.pickupFromStore ? 'Delivery partners will collect customer orders at your boutique.' : 'A separate pickup address is not part of this preview. MYOON will ask for it during review.'}
                </span>
              </Checkbox>
            </div>
          </Section>
        </div>

        <div className="split__aside">
          <div className="card card--flush">
            <div className="card__pad">
              <h2 className="section__title">Pin your entrance</h2>
              <p className="section__desc">Drop the pin on your door, not the middle of the building.</p>
            </div>
            <MapPicker
              draft={draft}
              invalid={Boolean(form.errors.pin)}
              onMove={(pin) => {
                update({ pin, pinPlaced: true });
                form.clear('pin');
              }}
            />
            {form.errors.pin ? (
              <div className="card__pad card__pad--tight">
                <ValidationMessage id="pin-error">{form.errors.pin}</ValidationMessage>
              </div>
            ) : null}
          </div>
        </div>

        <div className="card split__full">
          <Section title="Weekly opening hours" description="Switch a day off if you’re closed. Add a second period for a lunch break. If you close after midnight, enter the real closing time and we’ll treat it as the next day.">
            <div className="hourslayout">
              <HoursEditor
                hours={draft.hours}
                onChange={(hours) => {
                  update({ hours });
                  form.clear('hours');
                }}
              />
              <WeekChart hours={draft.hours} />
            </div>
            {form.errors.hours ? <ValidationMessage id="hours-error">{form.errors.hours}</ValidationMessage> : null}
          </Section>
        </div>
      </div>
    </OnboardingLayout>
  );
}
