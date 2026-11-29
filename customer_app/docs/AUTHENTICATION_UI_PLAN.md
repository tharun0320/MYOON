# Authentication implementation — current migration map

The corrected owner requirement is direct integration of the existing Flutter
code, not recreation from design references. The current source is exclusively
`C:\Users\Tharun\WearNow-Development\frontend` (read-only).

| Surface | Actual source and destination under `lib/features/auth/` | Entry |
|---|---|---|
| Welcome | `presentation/screens/login_screen.dart` | `/login` |
| Phone Login | `presentation/screens/phone_login_screen.dart` | `/login/phone` |
| OTP | `presentation/widgets/otp_modal.dart` | Modal on Phone Login |
| Email Login | `presentation/screens/email_login_screen.dart` | `/login/email` |
| Registration | State of the same `EmailLoginScreen` | Create one / Log in |
| Password recovery | `presentation/screens/reset_password_screen.dart` | `/login/reset-password` |
| New password | `presentation/screens/set_new_password_screen.dart` | `/set-new-password` |

There is no separate registration screen or full-page OTP screen. Original
spacing, Google Fonts styling, SVG artwork, reusable input/button widgets and
entrance timings are retained. `core/theme/app_colors.dart` is reused because
its authentication colors match the original values. The original Material
theme and bundled font weights are restored.

The existing pure authentication contract and disconnected preview repository
remain the service boundary. Local view states can show the OTP and recovery
layouts while explicitly stating that no SMS/email was sent. No successful
session or password update is simulated. All original form rules are preserved
in `domain/validators/auth_validators.dart`.

Current architecture, differences, source hashes, validation and on-device
screenshots are documented in [AUTH_SCREEN_MIGRATION_REPORT.md](AUTH_SCREEN_MIGRATION_REPORT.md).
The earlier Screen 01/02 reports describe superseded implementations retained
in the verified pre-migration snapshot; they are not the current UI specification.
