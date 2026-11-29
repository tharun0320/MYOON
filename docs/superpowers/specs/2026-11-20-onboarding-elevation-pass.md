# Onboarding design-elevation pass (2026-11-20)

Owner-approved ("Apply pass to app") after reviewing the before/after comparison in
`docs/design-previews/onboarding-skill-pass-v1/` (made with Anthropic's design-elevation and
frontend-design skills; brand palette and Inter kept). Styles only: no markup, logic or copy changed.

Applied in the owning stylesheets (backups: `docs/recovery/2026-11-20-onboarding-elevation-pass/`):

- `business-tax.css` (shared frame, Screens 2–7): `--bt-control` 52→48px, `--bt-radius` 8→10px; white card (was Pearl), 16px radius, soft purple-tinted shadow; page title 32px/650; progress label 14px/600, 6px segments; lede 16px; sections separated by one hairline and 32px space (turquoise accent removed); section titles and the GST question 20px/600; field labels 15px/500; typed text 16px/400 (ID fields 500, still uppercase; placeholders now ordinary case); hints 13px; buttons 48px, 15px/600; rail title small 13px label, step names 15px.
- `register.css` (Screen 1): 48px controls and button, 10px radius; card white with the same shadow; card title 26px/650; field labels 15px; feature tiles translucent white without shadow; hero tracking -0.04em.
- `review.css`: group titles 16px/600, summary values 400.
- `getting-started.css`: status block Pearl, 12px radius, title 600.
- `bank-payouts.css`: Show/Hide button inset 2px to fit the 48px field.

Deviation from the exploration: the pass had shrunk the GST question to label size; in the app it is a 20px heading, because it is the question the screen turns on.

Screenshots of the applied result: `docs/screenshots/onboarding-elevation-applied/` (1440 and 390).
