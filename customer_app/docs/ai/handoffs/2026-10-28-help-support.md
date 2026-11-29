# Current handoff
28 October 2026 · Codex · Basic Help & Support only.

## Result
Account WearNow Support & FAQ opens /account/help; Back preserves Account.
Reuses WN_UI Account white rounded cards; no standalone source Help screen.
Four verified frontend FAQs expand/collapse. Contact unavailable because no
verified contact is configured: explicitly marked as a customer-launch blocker.
No fabricated contact, refund promises, support hours or outbound integration.
My Orders switches to the existing Orders tab, preserving the navigation shell.
Settings has no help action and was left unchanged.

See [implementation report](../../HELP_SUPPORT_WN_UI_IMPLEMENTATION.md) and previous
[Shopping Location handoff](2026-10-28-shopping-location.md).
Shopping Location was verified in source and recorded tests/device evidence.
Checkpoint backups/help_before; preserve all other uncommitted work.

## Files
New lib/features/support/help_support_screen.dart, widget tests, Android journey
and screenshot driver. Existing lib edits limited to routes and Account callback.
Existing Account unsupported-action tests updated only for the supported action.
No backend, permissions, dependencies, shared component or bottom-nav changes.

## Verification
Final results appended below. Logs artifacts/help_*; captures docs/screenshots/help_support.

## Next action
Owner visual review. Verified support contact is required before customer launch.
Do not implement another screen. Stylist AI remains last.

## Final verification
- dart format completed; final check in artifacts/help_format_check.log.
- flutter analyze: no issues; flutter test: all 502 passed (498 prior + 4 Help tests).
- WearNow_Pixel_8_API_36 / emulator-5554 journey passed: Account entry, FAQ
  expansion/collapse, contact-unavailable presentation, My Orders tab switch and
  return to preserved Account. Standalone content tests cover 320dp at 1x/2x/3x.
- Three captures inspected against Account styling: 01_help_support.png,
  02_faq_expanded.png and 03_contact_unavailable.png. Wrapping and cards fit.
- Regular lib/main.dart restored after integration. No services or fixtures seeded.
No verified support contact exists; this remains a launch blocker, not a completed
contact channel. Edit ownership released at completion. Stop for visual review.
AI docs/skills validator passed (20 skills and local links). Existing lib hash audit confirms only routes and Account action changed. Formatting check: 296 files, zero changes. Regular app left on Help & Support for review.

