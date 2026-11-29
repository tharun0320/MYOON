# Email signup verification code (NEW customers)

Status: implemented locally; **hosted configuration NOT changed and NOT verified**.
No live email was sent, no account created, no hosted Supabase access was used.

## Root cause of "Frontend preview: registration is unavailable…"
`PreviewAuthRepository.signUpWithEmail` throws `UnsupportedError`, and
`AuthController.signUpWithEmail` maps that to this notice. The preview repository
is selected whenever the app is launched without
`WEARNOW_NEW_DEV_AUTH_APPROVED` + `SUPABASE_*` dart-defines (`lib/main.dart`),
so it is expected preview behaviour, not a Supabase failure. When configured,
the old flow instead showed "Check your email to confirm your account" with no
way to enter a code (link-based confirmation only).

## Flow
Name + Email + Password -> `auth.signUp` (no session) -> OTP screen (existing
`OtpVerificationScreen`, `email` mode) -> `verifyOTP(type: OtpType.signup)`
-> session -> existing router redirect -> Home (profile-name popup unchanged).
Resend: `auth.resend(type: OtpType.signup)`; 60 s local cooldown, max 3 resends,
server `over_email_send_rate_limit` mapped to a friendly message.
Safeguards: a session returned by `signUp` (confirmations disabled) is signed
out and rejected; an obfuscated "already registered" response (empty
`identities`) is reported as "account exists, sign in". Invalid, expired and
already-used codes share one message (Supabase returns the same `otp_expired`).
Login, Google, phone OTP, ProfileRepository and the Login visuals are untouched.

## Hosted preflight — 11 Nov 2026 (read-only, dashboard; NOTHING changed)
Project `wearnow-customer-dev` (`lwjkngivfhgkliqiucwv`, ap-south-1). Rollback
snapshot of current values:

| Setting | Current value |
|---|---|
| Allow new users to sign up | ON |
| Confirm email | **ON (already)** |
| Manual linking / anonymous sign-ins | OFF / OFF |
| Email provider | Enabled; secure email change ON, secure password change ON |
| Require current password / leaked-password check | OFF / OFF (Pro only) |
| Minimum password length | 9 (requirements: none selected) |
| `MAILER_OTP_EXP` (Email OTP expiration) | 3600 s |
| `MAILER_OTP_LENGTH` (Email OTP length) | **8** |
| Phone provider / Google provider | Disabled / Enabled |
| SMTP | Not configured (Supabase default mailer) |
| Confirm signup subject | `Confirm your email address` (default) |
| Confirm signup body | Default: "Confirm your email address / Follow the link below…" + `{{ .ConfirmationURL }}` link; **no `{{ .Token }}`** |

Preflight result: **FAILED — no hosted change made.**
1. **Templates are locked without custom SMTP.** The dashboard shows "Set up
   custom SMTP to edit templates". Custom SMTP is not approved, so the Confirm
   signup email cannot show a code; it only sends a link. The in-app code step
   cannot work on this project until SMTP is approved.
2. **OTP length mismatch:** hosted 8 digits vs app default 6. Fix either by
   setting hosted length to 6 (one setting; recommended, matches phone OTP) or
   by building with `SUPABASE_EMAIL_OTP_LENGTH=8` *after* adapting the code cells
   (8 cells at the 36 px minimum overflow a 360 dp phone).
3. Note: hosted minimum password length is 9, the app only checks non-empty;
   shorter passwords get the mapped "Password does not meet…" error.
4. `verifyOTP(type: OtpType.signup)` / `resend(type: signup)` in gotrue 2.27.3
   are compatible with Confirm email ON and 3600 s expiry.

### Change applied — 11 Nov 2026 (owner approved "Set hosted to 6")
Only change: Authentication -> Sign In / Providers -> Email ->
**Email OTP length 8 -> 6** (saved; reload confirmed 6). Re-read after save:
OTP expiry 3600, password min 9, Confirm email ON, signups ON, Email and Google
enabled, Phone disabled, email-provider switches unchanged. App default (6) now
matches; no `SUPABASE_EMAIL_OTP_LENGTH` define needed.
**Rollback:** same panel, set Email OTP length back to 8 and Save.
Still blocked: Confirm signup template (needs custom SMTP approval).

## Required hosted configuration (owner approval needed; not applied)
Dashboard -> Authentication:
1. Providers -> Email: enabled, **Confirm email = ON**.
2. Email OTP length (default 6; 6-10) must equal the app. If changed, build with
   `--dart-define=SUPABASE_EMAIL_OTP_LENGTH=<n>`. Default app value: 6.
3. Email OTP expiration (default 3600 s; max 86400). Not verifiable offline.
4. Templates -> **Confirm signup** (subject: `Your MYOON verification code`):

```html
<div style="font-family:Arial,sans-serif;max-width:420px;margin:auto;padding:24px">
  <h2 style="margin:0 0 12px">MYOON</h2>
  <p>Enter this code in the MYOON app to verify your email:</p>
  <p style="font-size:32px;letter-spacing:6px;font-weight:700;margin:16px 0">{{ .Token }}</p>
  <p style="color:#666">This code expires soon. If you did not create a MYOON account, ignore this email.</p>
</div>
```
5. SMTP: the built-in Supabase mailer is heavily rate limited (a few emails per
   hour, only to team members). Real customers need custom SMTP.
6. Android deep link/redirect settings are unchanged (code entry needs no link).

## Physical Android verification plan (after owner approves hosted config)
Pre-check MYOON is foreground and no call is active (see device-safety memory).
Build with the approved dev defines, then on the phone: (1) Create account with
an owner-controlled mailbox; confirm code email arrives with MYOON branding and
code length matches. (2) Wrong code -> inline error. (3) Wait for expiry or reuse
a code -> same safe error. (4) Resend: blocked 60 s, works after, stops at 3.
(5) Correct code -> Home, name popup appears once. (6) Kill/relaunch: session
restored. (7) Sign out, sign in with password. (8) Sign out, Google and phone
OTP regression. (9) Sign in as a different account: no cached data from the first.
