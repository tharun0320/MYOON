---
name: MYOON Seller Portal
description: Store workspace for fashion sellers on MYOON. Direction A, Refined Enterprise (approved 2026-11-26, rolled out in Phase 12B).
colors:
  blueberry-purple: "#433b88"
  blueberry-deep: "#352e70"
  blueberry-wash: "#eceaf7"
  lavender-line: "#dcd9f0"
  soft-lavender: "#b7b9e6"
  turquoise-blue: "#00a8a8"
  accessible-dark-teal: "#006b6b"
  turquoise-wash: "#dcf3f3"
  chart-previous: "#4fa8a8"
  chocolate-brown: "#462a20"
  icy-glaze: "#e9edf8"
  workspace-mist: "#f0f2f8"
  pearl-white: "#f8f8fc"
  panel-white: "#ffffff"
  slate-gray: "#788397"
  slate-strong: "#5b6578"
  silver: "#dde3ef"
  silver-strong: "#c8d0e0"
  hairline: "#e6eaf3"
  row-hover: "#f6f7fb"
  warn-amber: "#9a5b00"
  warn-dot: "#d48a00"
  warn-wash: "#fbf0dc"
  danger-red: "#b42335"
  danger-line: "#f0c2bf"
  danger-wash: "#fbe5e8"
typography:
  caption:
    fontFamily: "Inter, Segoe UI, system-ui, sans-serif"
    fontSize: "0.75rem"
    fontWeight: 500
    lineHeight: 1.35
  label:
    fontFamily: "Inter, Segoe UI, system-ui, sans-serif"
    fontSize: "0.8125rem"
    fontWeight: 550
    lineHeight: 1.3
  table:
    fontFamily: "Inter, Segoe UI, system-ui, sans-serif"
    fontSize: "0.875rem"
    fontWeight: 400
    lineHeight: 1.4
  body:
    fontFamily: "Inter, Segoe UI, system-ui, sans-serif"
    fontSize: "0.9375rem"
    fontWeight: 400
    lineHeight: 1.5
  section-title:
    fontFamily: "Inter, Segoe UI, system-ui, sans-serif"
    fontSize: "1rem"
    fontWeight: 650
    lineHeight: 1.35
    letterSpacing: "-0.01em"
  subsection:
    fontFamily: "Inter, Segoe UI, system-ui, sans-serif"
    fontSize: "1.125rem"
    fontWeight: 650
    lineHeight: 1.3
  figure-phone:
    fontFamily: "Inter, Segoe UI, system-ui, sans-serif"
    fontSize: "1.25rem"
    fontWeight: 650
    lineHeight: 1.15
    fontFeature: "tnum"
  title-phone:
    fontFamily: "Inter, Segoe UI, system-ui, sans-serif"
    fontSize: "1.375rem"
    fontWeight: 650
    lineHeight: 1.25
  page-title:
    fontFamily: "Inter, Segoe UI, system-ui, sans-serif"
    fontSize: "1.5rem"
    fontWeight: 650
    lineHeight: 1.25
    letterSpacing: "-0.02em"
  figure:
    fontFamily: "Inter, Segoe UI, system-ui, sans-serif"
    fontSize: "1.75rem"
    fontWeight: 650
    lineHeight: 1.1
    letterSpacing: "-0.025em"
    fontFeature: "tnum"
  figure-large:
    fontFamily: "Inter, Segoe UI, system-ui, sans-serif"
    fontSize: "1.875rem"
    fontWeight: 650
    lineHeight: 1.1
    fontFeature: "tnum"
  placeholder-letter:
    fontFamily: "Inter, Segoe UI, system-ui, sans-serif"
    fontSize: "3rem"
    fontWeight: 600
rounded:
  micro: "4px"
  tag: "6px"
  control: "8px"
  panel: "10px"
  pill: "999px"
spacing:
  "1": "4px"
  "2": "8px"
  "3": "12px"
  "4": "16px"
  "5": "20px"
  "6": "24px"
  "8": "32px"
components:
  button-primary:
    backgroundColor: "{colors.blueberry-purple}"
    textColor: "{colors.panel-white}"
    rounded: "{rounded.control}"
  button-primary-hover:
    backgroundColor: "{colors.blueberry-deep}"
  button-secondary:
    backgroundColor: "{colors.panel-white}"
    textColor: "{colors.blueberry-purple}"
    rounded: "{rounded.control}"
  panel:
    backgroundColor: "{colors.panel-white}"
    rounded: "{rounded.panel}"
  kpi-strip:
    backgroundColor: "{colors.hairline}"
    rounded: "{rounded.panel}"
  nav-rail:
    backgroundColor: "{colors.icy-glaze}"
  nav-item-active:
    backgroundColor: "{colors.panel-white}"
    textColor: "{colors.blueberry-purple}"
    rounded: "{rounded.control}"
  work-area:
    backgroundColor: "{colors.workspace-mist}"
---

# Design System: MYOON Seller Portal

<!-- Phase 12B (2026-11-26). Direction A "Refined Enterprise", approved by the owner after the pilot and
     now applied across the store workspace in C:\Users\Tharun\MYOON_UI_V2. Approved onboarding screens
     keep their own approved styling and are not governed by the scale below. Qualitative language comes
     from the owner's Phase 12 / 12B briefs. -->

## Overview

**Creative north star: "The Well-Run Counter."** This is a store's back office that a busy owner can trust at a glance: calm surfaces, exact numbers, and the next action always in the same place. The tone is professional, contemporary, confident and refined. Fashion comes through product photography and precise detail, never through decoration on working screens.

This is an Operate surface, so familiar admin patterns are deliberate: a left rail, a title row, tabs, filters and tables. The brand lives in the tinted Icy Glaze rail, Blueberry Purple for actions and selection, Chocolate Brown text, the teal family for completed states, and product thumbnails leading every order, product and inventory row.

Anti-references: generic AI SaaS dashboards (icon-tile KPI cards, gradients, glow, coloured side bars), template marketplaces, startup landing pages, decorative banking apps, Dribbble concepts and Tailwind/shadcn starters.

## Colors

The palette is fixed by the owner. The design decision is which role each colour plays.

### Primary
- **Blueberry Purple** (#433B88) marks primary buttons, links, the current navigation item's text, KPI glyphs and "with the store" bars. **Blueberry Deep** is its hover state.
- **Lavender line** (#DCD9F0) and **Blueberry wash** (#ECEAF7) are the only purple tints. They are used for support-reply tint, notices and borders.

### Secondary
- **Accessible Dark Teal** (#006B6B) marks completed or positive states, the selected tab and the selected period. It carries white text at 6.3:1.
- **Turquoise Blue** (#00A8A8) is for non-text marks only: the focus ring and the "with the rider" bar.
- **Chart previous** (#4FA8A8) is the comparison series.

### Neutral surfaces
| Surface | Colour |
|---|---|
| Rail | Icy Glaze #E9EDF8 |
| Work area | Workspace Mist #F0F2F8 |
| Panels | White |

Panels have a Silver #DDE3EF border. **Hairline** #E6EAF3 divides rows and KPI cells, and **Silver strong** #C8D0E0 is the brand divider.

**Why Workspace Mist:** chosen in Phase 12B over Pearl White #F8F8FC. It doubles panel-to-ground contrast (1.06:1 → 1.12:1), and secondary text on it still reads at 5.2:1.

### Text
- **Chocolate Brown** is all primary text.
- **Slate Strong** #5B6578 is labels and meta text, at 5.2–6:1.

### Semantic
| Meaning | Text | Dot | Wash | Line |
|---|---|---|---|---|
| Warning | Amber #9A5B00 | #D48A00 | #FBF0DC | — |
| Danger | Red #B42335 | — | #FBE5E8 | #F0C2BF |

### Named rules
- **One filled colour per table.** Forward actions (Confirm, Mark ready) are filled Blueberry Purple. Everything else is outlined.
- **Three meanings in the pipeline:** purple while the store holds the order, turquoise or teal with the rider or delivered, grey when cancelled.
- **Status is a dot plus a word.** Colour never carries a status alone.
- **Unknown values stay unknown.** A missing amount reads "Pending MYOON policy" or "Not available", never ₹0.00.

## Typography

Everything inside the store workspace uses Inter (self-hosted, variable), by owner decision. That includes the guard loading states in front of a store, so store pages request only the Inter file. Onboarding keeps its approved type.

There is one family, and hierarchy comes from size, weight and tone on a fixed rem scale:

| Role | Size and weight | Notes |
|---|---|---|
| Caption | 12px | |
| Label | 13px / 550 | Slate Strong |
| Table | 14px | Fixed by the Products test |
| Body | 15px | |
| Section title | 16px / 650 | |
| Subsection | 18px | |
| Figure, phone | 20px | Tabular figures |
| Page title, phone | 22px | |
| Page title | 24px / 650 | |
| Figure | 28px | 24px on laptops |
| Large figure | 30px | |

Money and counts use tabular numerals. Codes such as SKUs and settlement references are the only monospace text.

**Named rule:** no eyebrows and no all-caps labels. Navigation labels at 11px are the one size below the scale; they are needed for the 84px tablet rail and the five-tab phone bar.

## Layout

- **Shell:**
  - an Icy Glaze rail beside a Workspace Mist work area;
  - rail widths: 248px from 1440px, 224px on laptops (as in V1), an 84px icon rail on tablets, and the five-tab bottom bar under 768px;
  - page titles sit at the top of the work area.
- **Rhythm:** a 4px grid. 16px between page blocks, 20px panel padding (16px on phones), and 10–12px table cell padding.
- **Density:**
  - tables are the densest regions;
  - short first lines (codes, references, status) never break mid-word, and secondary lines may wrap;
  - related values share one cell rather than one column each: transaction and order, type and payment, product and category, review status and date updated.
- **Responsive behaviour:**
  - layouts change structurally, not by scaling type;
  - KPI strips are one row from 1100px, and below that use full rows only (never an empty cell);
  - tables become labelled cards at their existing breakpoints;
  - no horizontal page scroll down to 360px;
  - status tab strips scroll sideways by design.

## Elevation & Depth

Flat. Panels are separated by a 1px Silver border on Workspace Mist, with no shadow. Only floating layers get a soft offset shadow: the store switcher menu, the phone "More" sheet, dialogs and the toggle knob.

## Shapes

| Element | Radius |
|---|---|
| Micro marks | 4px |
| Tags and chips | 6px |
| Controls and navigation items | 8px |
| Panels and KPI strips | 10px |
| Count badges only | 999px (pill) |

## Components

### KPI strip (`.kpi-strip`, components.css)
- One bordered strip of figures divided by hairlines, instead of separate icon-tile cards.
- Each cell has a 16px glyph beside its label (Blueberry, or amber/red on cells that ask for attention), then the figure, then one line of context.
- Used on Overview, Orders, Products, Inventory and Payments.
- Analytics keeps its own container-query grid, which protects money values from wrapping, styled the same way.

### Tables
- The header is a quiet labelled rule (13px / 550, Slate Strong, Silver bottom border), not a filled bar.
- Rows are divided by hairlines and tinted on hover.
- Each row leads with the product photo, or a placeholder letter set in Inter.
- A row link that opens a record uses a chevron, never "more" dots.

### Buttons
- Primary: filled Blueberry Purple. Secondary: white with a Silver border. Ghost: low emphasis.
- 44px touch targets on touch layouts.
- A visible label must match its accessible name. For example, "Request changes" has the accessible name "Request changes for <product>".

### Navigation
The current section is a white sheet with a Silver border on the tinted rail. The Orders count is a solid Blueberry pill.

### Grouped sections
Where items belong together, they sit as columns divided by hairlines inside one panel, never as cards inside a card. Examples: the role summaries on Team, and the stock figures in Analytics' "Inventory now".

### Conversation
Support replies are tinted Blueberry wash, and seller messages are white. Each message names its author; there is no coloured side bar.

## Terminology

| Use | Instead of |
|---|---|
| Ready for dispatch | Ready for pickup (MYOON has no customer pickup) |
| Store | Boutique, wherever it means the participating store |
| Changes requested | Changes needed (MYOON returned the product) |
| + N change request in review | + N change req. |
| Request changes | Changes (the action on an approved product) |

The contract enums and values are unchanged; the portal maps them to these words. The legacy `/apply` form still says "boutique", because its step titles come from the shared contracts.

## Do's and Don'ts

### Do:
- Lead with what needs the seller now.
- Show unavailable values as unavailable.
- Keep the same component for the same job on every screen.
- Keep codes whole on one line.

### Don't:
- Don't use icon tiles, nested cards, gradients, glows or coloured side bars on boxes.
- Don't repeat a number without a reason. Tab counts and the KPI strip are a known, accepted overlap.
- Don't use Turquoise #00A8A8 for text.
- Don't introduce a second typeface or an off-scale size or radius inside the store workspace.
