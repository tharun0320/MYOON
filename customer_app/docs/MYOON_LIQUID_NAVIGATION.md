# Myoon liquid bottom navigation — 4 November 2026 (Claude)

Owner request: the selected peach background should flow between tabs as one
elastic liquid shape. Navbar design, icons, height, typography, padding, outer
radius, routing, tab state and back behaviour are unchanged; no packages added.

## How it works
- **One shape** ([liquid_nav_indicator.dart](../lib/app/navigation/liquid_nav_indicator.dart)):
  `LiquidNavPainter` draws a single path behind the fixed icon row, clipped to
  the bar's 24 dp rounded bounds inside a `RepaintBoundary`. The path is two
  rounded caps (16 dp corners) joined by cubic Bézier top and bottom contours.
  While stretched, the contours sag into a neck (up to 20% of the height per side)
  and the trailing cap thins (up to 22%), so it reads as liquid being pulled; at
  rest the path is exactly the original rounded pill (tested).
- **Two edges, two springs** (`LiquidMotion`): the edge in the travel direction
  leads on a lightly damped spring (stiffness 300, damping ratio .82, ~1%
  overshoot); the other edge trails on a critically damped spring (stiffness 230)
  that starts 70 ms later. Longer trips soften both springs slightly.
  - Stretch (0–120 ms): leading edge races ahead; peak gap ≈ half the trip.
  - Flow: both edges travel; the liquid covers the tabs in between.
  - Contract: trailing edge catches up and the neck/thinning relax.
  - Settle: the lead spring's ~1% overshoot gives a subtle squash; settled in
    ~510–590 ms by distance (controller 700 ms so springs finish exactly).
- **Colours** follow the liquid: only the source and destination tabs tint, and
  only while the liquid covers their centre, so the destination icon/label turn
  terracotta as the liquid arrives and intermediate tabs stay cocoa brown.
- **Rapid taps**: each new target starts a new motion from the edges currently on
  screen (no reset, no second blob); the latest tap always wins and the bar's
  `currentIndex` stays the navigation shell's source of truth.
- **Reduced motion, resize, RTL**: reduced motion and layout changes snap to the
  target pill; positions come from the measured bar width, five slots and the
  pill insets, mirrored for RTL. Only the liquid layer and the five icon/label
  widgets rebuild per frame.

## Files
`lib/app/navigation/liquid_nav_indicator.dart` (new),
`lib/app/navigation/original_bottom_navigation_bar.dart` (stateful liquid host;
tab buttons no longer paint their own background), `test/app/bottom_navigation_test.dart`,
`test/app/liquid_nav_indicator_test.dart` (new),
`integration_test/myoon_liquid_nav_test.dart` (new).

## Verification
Analyze clean; 679 tests (rest pill = original shape, connected neck, lead/trail
springs and settle, Home→Orders spans Categories and Stylist AI with >2× rest
width and no jumps, Account→Home left edge leads, mid-flight redirect continues
from the drawn shape, destination colour arrives with liquid, reduced motion
snaps, RTL, 320 dp and 1.5× bar geometry). Pixel 8: liquid journey passed with
8× slow motion for capture (logged edges Home→Orders 4–159, 130–280, 184–298 dp;
rest 70.7, peak 155 dp), rapid switching settled on Orders, reduced motion
snapped; navigation journey (five tabs, Search/Cart/Store back) passed. Frames:
`docs/screenshots/myoon_liquid_nav/flow_strip.png`. Frame pacing not profiled.

## Dual-spring update — 4 November 2026 (owner reference)
Replaces the earlier delayed-trail model with the owner's equations.
- `EdgeSpring`: underdamped solution
  y(t) = e^(−ζω₀t)·[y₀·cos(ω_d t) + ((v₀ + ζω₀y₀)/ω_d)·sin(ω_d t)], ω_d = ω₀√(1−ζ²).
  From rest (v₀ = 0, y₀ = start − target) it equals the reference
  x(t) = 1 − e^(−ζω₀t)[cos(ω_d t) + (ζω₀/ω_d) sin(ω_d t)] (unit-tested to 1e-9).
- Leading edge ω₀ 19, ζ 0.55 (≈12.6% overshoot); trailing edge ω₀ 11, ζ 0.72
  (≈3.8%). No artificial delay. Right travel: right edge fast, left edge slow;
  left travel swaps. Edges are tab pill edges (centre ± half the resting width)
  from the measured five-slot layout; the painter clamps them inside the bar, so
  overshoot flattens against the rounded clip. Settles within 1% by ~610 ms; the
  controller runs 900 ms so springs finish exactly at the resting pill.
- Redirect: a new tap starts both springs from the edges' current positions and
  velocities (analytic derivative), so motion bends toward the latest tab with no
  jump or second shape (position and velocity continuity unit-tested).
- Jelly deformation reduced (neck 14%, trailing thinning 15%).
- Colours are proximity-based for every tab: full while the liquid covers the
  icon, fading over 60% of a pill width outside it; intervening tabs tint while
  covered and return to cocoa brown.

Verified: analyze clean; 681 tests. Pixel 8 (adb reconnected once after the
device went offline mid-run; rerun clean): all listed moves passed with widest
stretch Home→Categories 102, Home→AI 106, Home→Orders 172, Home→Account 205,
Account→Home 212, Orders→Categories 99, Categories→Account 169 dp (rest 70.7);
rapid Home→Orders→Categories→Account settled on Account at rest width; reduced
motion snapped; navigation regression journey passed. Frames (8× slow-motion
capture): `docs/screenshots/myoon_liquid_nav/flow_strip.png` and per-move files.
Narrow widths covered by widget tests (320 dp, 1.5×). No video recording.

