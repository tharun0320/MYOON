# MYOON Seller — account entry (Screen 1), "Quiet Editorial Commerce"

An isolated design preview of the seller account-entry screen: create an account or sign in, by mobile number and a one-time code. It replaces nothing. No Seller Portal, Customer App, Admin Panel, Supabase or SQL file is imported or changed, and Screens 2–7 are untouched.

## Run it

From this folder (uses the workspace's installed React, Vite and Playwright; nothing to install):

```bash
node ../../../node_modules/vite/bin/vite.js
```

Then open <http://localhost:5197/>. The dark bar at the bottom is preview chrome, not design: it says what is simulated, sets which account the simulated server finds for a number, and links the three layout directions (`#/a`, `#/b`, `#/c`).

The preview code is `246810` and is shown on the code step.

```bash
node scripts/review.mjs              # screenshots of every state + 94 flow, layout, contrast and axe checks
node scripts/capture-directions.mjs  # the three directions at 1440 and 390
```

## What is simulated

Nothing talks to a provider. Sending and checking the code are timers; the code is a fixed value shown on screen; "which account this number has" is the preview bar's setting. After a successful step the screen says where the Seller Portal would go and that no account or session was created.

The onward rule is the portal's own (`resolveLanding`): one active store → the store; several → the store picker; otherwise an application → its status; otherwise → apply. A new account continues to business details, step 2 of 7.

## Three directions

Screenshots: `screenshots/directions/`. All three hold the same working form.

| | A. Minimal Editorial | B. Contemporary Commerce | C. Fashion Studio |
|---|---|---|---|
| Composition | Brand and one large serif heading on the canvas; the form on one white column | One bordered panel, a mode control, numbered steps | A purple block on a lilac woven field carries the brand and heading; form beside it |
| Distinctiveness | High, from type scale and space alone | Low: reads as any commerce sign-in | Highest, but from colour mass |
| Professional appearance | Calm and deliberate | Competent and familiar | Bold; the weave and the teal tab read as decoration |
| Readability | Strong: one heading, one form | Strong | The block competes with the form |
| Mobile | Heading band, then form; primary action above the fold | Good | The block costs 250px before the form starts |
| Fashion relevance | Editorial typography | None | Most explicit |
| Ease of implementation | Simple grid, no assets | Simplest | Absolute positioning, more breakpoints |
| MYOON branding | Purple as accent only | Purple as accent only | Purple fills a third of the screen |

**Chosen: A.** It is the only one where the form is the single white surface and the only saturated object is the primary button, so the eye lands on the action. It gets its character from typography and negative space rather than from a decorative layer, which is the opposite of the rejected direction. It also extends cleanly to Screens 2–7: the canvas side takes each step's heading, the white column takes its form. C was the runner-up, but a large purple field repeats the "purple everywhere" problem, and its texture and tab are ornaments that need defending. B is safe and forgettable.

## The design

- **Composition:** the brand top-left, one display heading anchored bottom-left, the form at a fixed height on the right. The eye travels brand → form → heading; the diagonal is what uses the empty canvas.
- **Colour:** canvas `#F6F7F5`, surface `#FFFFFF`, text `#24242B`, secondary `#6B6D75`, MYOON purple `#433B88` for actions, links and focus only, deep teal `#007A7D` for confirmed states only, soft lilac `#E8E7F1` for "this is simulated" notes only, dividers `#E1E3E5`.
- **One added colour:** input outlines use `#878A93`, because the palette's border `#E1E3E5` is 1.3:1 on white and an input edge needs 3:1.
- **Type:** Manrope for everything in the interface; Newsreader for the one display heading (regular weight, −0.022em tracking, hand-set line breaks). Nothing is uppercase or italic.
- **Shape:** 4px corners on controls, no shadows, no gradients, hairline dividers.
- **Motion:** one 220ms fade when a step of the form replaces another. Removed under reduced motion.
- **Form:** one question at a time (number, code, then email for a new account). Answers already given collapse to a row with "Change" or a confirmed mark.
- **Phone:** the heading becomes a short canvas band, the form follows on white, and the account switch stays in the header.

## Reusable foundation

`foundation/` is separate from the screen so later pages can import it unchanged.

| File | Holds |
|---|---|
| `foundation/tokens.css` | Palette and colour roles, type families and scale, spacing, control sizes, radius, focus, motion |
| `foundation/base.css` | Reset, element defaults, the single focus treatment, reduced motion |
| `foundation/components.css` | Brand mark, display heading, buttons, text action, field and input, summary row, note |
| `foundation/ui.tsx` | `BrandMark`, `Button`, `LinkButton`, `TextField`, `SummaryRow`, `Note` |

Key values: body 16px, labels 14px, fine print 13px, display 40 / 56 / up to 104px; spacing 4, 8, 12, 16, 24, 32, 48, 64, 96; inputs and primary buttons 52px tall, smallest target 44px; focus is a 2px purple outline with a 2px offset.

## Critique and what changed

Removed or fixed after looking at the renders:

- The paragraph under the heading: it repeated the form title.
- The second account-switch line under the form: the header already has it.
- The form title on result states: "Sign in to your seller account" sat directly above "You're signed in."
- The field took focus on load (a development-mode artefact), so the screen never showed at rest.
- The form was vertically centred, so its title jumped when a step changed height. It now starts at a fixed height.
- "Step 1 of 7" sat 17px off the heading's baseline. They now share one.
- On phones the step line was pinned to the bottom, leaving a blank gap. It now follows the form.
- At 768px the screen was a stretched phone layout and the heading broke into four lines. The split now starts at 768px and the line breaks are set by hand.

Still open to taste: the left canvas is intentionally empty above the heading, and the result states have no primary button because a real flow would redirect.

## Verification

`node scripts/review.mjs`: all 94 checks pass.

- Layout at 1440, 1280, 768, 390 and 360: no horizontal scroll, every control at least 44px tall, both fonts loaded, nothing focused on load.
- Flows at 1440 and 390: empty number refused; keyboard-only entry to the code step; locked number while sending; wrong code refused; resend disabled during the countdown; "Change" keeps the number; new account continues to email and then to business details; an existing number is signed in instead; sign-in lands on `/apply`, `/s/:storeId` and `/select-store` by account state; an unknown number on sign-in can continue as a new account without re-verifying.
- axe WCAG A/AA: no violations in eight states at both widths.
- Contrast: text 14.3:1 on canvas, secondary text 4.8:1 on canvas and 5.2:1 on white, button label 9.5:1, error text 6.5:1, input outline 3.5:1, focus outline 9.5:1.

## Limitations

- **Fonts come from Google Fonts at run time**, because Manrope and Newsreader are not on this machine and nothing may be installed. Offline, the page falls back to Segoe UI and Georgia. Production should self-host them (`@fontsource-variable/manrope` and `@fontsource-variable/newsreader`, which needs approval to install).
- **Sign-in by mobile and code is an assumption** taken from the teardown PDF. The Seller Portal records the sign-in method (email code or password) as an open owner decision, and its real sign-in is not connected.
- The terms line names Seller Terms and a Privacy Policy that do not exist yet, so they are not links.
- Tested in Chromium only. No Safari, Firefox, physical phone or screen-reader pass.
- Of the skills asked for, only Frontend Design is installed here. UI UX Pro Max, Taste Skills and Hallmark are not, and nothing was installed.
