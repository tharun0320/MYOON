# Help & Support — V1 implementation

## Source and scope
WN_UI has no dedicated Help screen. Inspected read-only
src/screens/AccountScreen.jsx, including AccountGroupCard, AccountSettingRow and
its Support/FAQ toast placeholder. Reused existing Flutter AccountGroupCard and
AccountSettingRow without modifications. White 20dp cards, purple/slate text,
orange support accent, subtle dividers and existing Plus Jakarta Sans match
Account/Settings. Native ExpansionTile supplies accessible FAQ controls and
natural wrapping. This is a new composition of Account patterns, not a port of
an absent dedicated source screen.

## Behavior and navigation
lib/features/support/help_support_screen.dart is a simple stateless screen with
local expansion/PageStorage state. No repository, duplicate customer state or
new packages. FAQs are sourced from existing BUSINESS_RULES and implemented
Cart, Checkout and Shopping Location behavior: separate boutique carts, one
boutique per checkout, shopping areas separate from addresses, no real orders
in this frontend preview. No refund/delivery/hour claims.

Account WearNow Support & FAQ opens root /account/help. Back returns to preserved
Account state. My Orders switches to the existing /orders tab using GoRouter.go,
matching Account's Orders action; it does not push a duplicate navigation shell.
Settings has no existing help action, so its layout is unchanged. Existing
/account route protection applies. Bottom navigation and locked components are
unchanged. No chatbot, tickets, chat, outbound requests or external launchers.

## Contact availability — launch blocker
AppConfig has no configured support contact; its legal/API URLs are not support
contacts. No verified support email/phone has been supplied. Contact Support
therefore explicitly displays unavailable feedback and a launch-blocker notice.
There is no fabricated address, clickable dead contact action or claimed message
submission. Before customer launch the owner must supply and verify a contact;
that future configuration must include an approved working contact action.
No speculative contact service/configuration architecture was introduced.

## Verification and handoff
New widget tests cover Account entry/Back, FAQ expansion/collapse, missing contact,
Orders navigation and 320dp 1x/2x/3x text. Existing Account unavailable-menu tests
remove only the now-supported Help action; menu-order coverage stays intact.
Android integration_test/help_support_test.dart with matching screenshot driver
covers the same journey. Results are recorded in [handoff](ai/HANDOFF.md).
Logs: artifacts/help_*. Checkpoint: backups/help_before, including library hashes.
Expected existing lib delta: routes.dart and Account callback only.

[Main screen](screenshots/help_support/01_help_support.png) ·
[Expanded FAQ](screenshots/help_support/02_faq_expanded.png) ·
[Unavailable contact](screenshots/help_support/03_contact_unavailable.png).

Stop for visual approval. No next screen is authorized.

Final checks: analysis clean, all **502 tests passed**, Pixel 8 journey passed.
Three screenshots manually inspected; no WN_UI edits or locked component changes.
