# Step 01A: Phone (mobile OTP) authentication setup

Date: 28 November 2026
Project: Supabase `wearnow-customer-dev` (ref `lwjkngivfhgkliqiucwv`, region ap-south-1 Mumbai)
Application: `seller_portal` (the Supabase project is shared with `customer_app`)

## 0. Status

| Item | Status |
|---|---|
| Phone provider on hosted project | **Off.** Nothing was changed. |
| SMS provider credentials | **None entered.** The owner has to supply them (section 5). |
| DLT registration (India) | **Not started.** The owner has to do it (section 5.2). |
| Real SMS sent | **None.** |
| Phone OTP login working | **No.** Not tested, and nothing will be claimed until delivery and verification both pass (section 8). |
| Email and Google login | Still on and untouched. |
| Code, SQL, schema, migrations | None changed. This file is the only thing added. |

**This stage has stopped.** The next step depends on the owner (section 10).

---

## 1. What phone authentication means

The seller types their mobile number. MYOON asks Supabase to send a one-time code by SMS. The seller types that code back, and Supabase checks it. If the code matches and has not expired, Supabase signs the seller in.

There is no password. Holding the phone is the proof of identity.

## 2. Who does what

| Part | Job |
|---|---|
| **Seller portal (website)** | Collects the number and the code, then calls Supabase. It never creates or checks codes itself. |
| **Supabase Auth** (GoTrue v2.199.0 on this project) | Creates the random code, stores it hashed, asks the SMS provider to send it, checks the code typed back, enforces expiry and rate limits, and creates the session. |
| **Twilio** | The SMS carrier gateway. It takes the message from Supabase and delivers it to the phone through Indian mobile operators. It knows nothing about MYOON accounts. |
| **DLT (India, TRAI rule)** | A government-mandated registry on the operator portals. Indian businesses must register themselves, their sender name, and the exact text of each message. If a message does not match a registered template, the operators block it. |
| **MYOON database (later stage)** | Decides whether a signed-in person is actually a seller, which store they belong to, and what role they hold. Supabase Auth does not decide this. |

## 3. How a code travels, and how it is checked

```
Seller's browser          Supabase Auth                 Twilio            Indian operator     Phone
  | signInWithOtp(+91…) ->  |                              |                    |                |
  |                         | makes a 6-digit code, keeps   |                    |                |
  |                         | only a hash, starts a 300 s   |                    |                |
  |                         | timer                         |                    |                |
  |                         | -- send "{{code}} is your…" ->|                    |                |
  |                         |                              | -- DLT check ----->|                |
  |                         |                              |                    | -- SMS ------->|
  | verifyOtp(+91…, code) ->|                              |                    |                |
  |                         | hashes typed code, compares, |                    |                |
  |                         | checks timer, deletes code   |                    |                |
  | <- session (tokens) ----|                              |                    |                |
```

- The code is used once. After a successful check, it is gone.
- A wrong code is refused. An expired code is refused even if it is correct.
- Twilio never sees whether the code was typed back correctly. With the plain Twilio provider, Supabase alone does the checking.

## 4. How sessions work

After verification Supabase returns two tokens.

- **Access token:** a signed JWT, valid for 1 hour by default. The website sends it with every request, and the database's Row Level Security reads `auth.uid()` from it.
- **Refresh token:** used quietly by `supabase-js` to get a new access token before the old one expires.

**Logout** (`supabase.auth.signOut()`) revokes the refresh token and clears the browser's stored session.

Being signed in only proves "this person controls this phone number". It does **not** prove "this person is a seller" (section 7).

---

## 5. What was inspected (read-only)

| Check | Method | Result |
|---|---|---|
| Project reachable | Supabase MCP `list_projects` | `ACTIVE_HEALTHY`, Postgres 17. No longer hibernated. |
| Auth server version | `GET /auth/v1/health` | GoTrue **v2.199.0** |
| Enabled providers | `GET /auth/v1/settings` (public, publishable key only) | email **on**, google **on**, phone **off**, anonymous off, SAML off |
| Phone confirmations | same | `phone_autoconfirm: false`, so confirmations are **on** (required) |
| Email confirmations | same | `mailer_autoconfirm: false`, so they are on |
| Signups | same | `disable_signup: false`, so open (customer app needs this) |
| SMS provider field | same | `twilio`. This is only the default selection. No credentials are configured, and phone is off. |
| Existing users | SQL count on `auth.identities` / `auth.users` | 2 email identities and 4 Google identities across 4 users. 0 users have a phone. |
| OTP expiry, OTP length, SMS rate limits | **Not readable** with the tools available | Neither the public settings endpoint nor the MCP connection exposes them. The owner reads them in the dashboard (section 6). No personal access token was requested. |

### Code inspected

**Seller portal**
- Returning sign-in by mobile OTP is approved as a design (`docs/MYOON_PHASE13B_SELLER_AUTHENTICATION_UI.md`).
- Only fixture and not-configured adapters exist. `seller_portal/src/app/not-configured-repositories.ts` refuses every OTP call.
- No Supabase auth adapter is written yet, so turning on phone auth changes nothing in the seller portal by itself.

**Customer app**
- `customer_app/lib/features/auth/data/repositories/supabase_auth_repository.dart:141` calls `signInWithOtp(phone:)` **without** `shouldCreateUser`, so it **creates** customer accounts by phone.
- `PhoneLoginScreen` and a six-digit `OtpVerificationScreen` already exist.

## 6. Provider choice

| Option | Verdict |
|---|---|
| **Twilio (Programmable Messaging + Messaging Service)** | **Recommended.** It is a built-in Supabase provider. Supabase keeps control of the code (300 s, 6 digits, 60 s cooldown all apply), so the settings below are enforceable. Price to India is **US$0.0832 per SMS segment** (Twilio India pricing page, "current as of November 2026"), plus US$0.001 per failed message. Requires DLT (see below). |
| Twilio Verify | Also built in, but **Twilio** generates and checks the code. Supabase's expiry and length settings would not govern it, which conflicts with this stage's settings and with "Supabase verifies the OTP". Cost is US$0.05 per successful verification **plus** the SMS fee. Whether Verify spares an Indian business from DLT is **not confirmed** by any Twilio page read. Keep it as a fallback, and ask Twilio support if the DLT route stalls. |
| Textlocal | **Rejected.** Webex Interact says Textlocal Messenger closed on 31 July 2026 (services and APIs stopped). Supabase lists it only as "community-supported". |
| MessageBird, Vonage | Built in, but not evaluated for India in this stage. Not needed unless Twilio fails. |
| Custom SMS Hook (MSG91, etc.) | Not used. It needs separate approval. |

**DLT finding (Twilio India guidelines page):**
- Domestic traffic needs company **and** Sender ID registration on an operator DLT portal *before* registering with Twilio.
- Twilio supports DLT-registered **alphanumeric** Sender IDs (about 10 business days to provision) and short codes.
- Numeric long codes are **not** supported.
- Twilio says international-origin traffic needs no DLT, but MYOON is an Indian business sending to Indian users, so the domestic, DLT route is the compliant one.

**Twilio trial account:**
- Sends only to verified recipient numbers (a handful).
- Adds a "Sent from a Twilio trial account" prefix.
- Cannot use an alphanumeric sender.
- Expires after 30 days.

The prefix means trial messages cannot match a DLT template. A trial is therefore enough to prove wiring to one verified number, but production India delivery needs an **upgraded (paid) account**. That is a purchase decision for the owner, and nothing has been bought.

## 7. Owner steps (do these yourself; never paste secrets into chat)

### 7.1 Twilio account and credentials
1. Sign up at twilio.com. Verify your own email and mobile number.
2. **Account SID** (starts with `AC…`) and **Auth Token** are on Console home, under "Account Info".
   - The Account SID is the account's username.
   - The Auth Token is its password, so treat it like one. If it is ever exposed, rotate it from the same panel.
3. **Messaging Service SID** (starts with `MG…`): go to Console → Messaging → Services → *Create Messaging Service*.
   - Name it `MYOON OTP` and choose the use case "Verify users / OTP".
   - After step 7.2 is approved, add the approved alphanumeric Sender ID to its **Sender Pool**.
4. **Abuse protection in Twilio:**
   - Messaging → Settings → **Geo permissions**: allow **India only**.
   - Turn on SMS pumping protection or Fraud Guard if your account offers it.
   - Set a low usage alert or trigger (Console → Billing).
5. Upgrading from trial needs a payment method. That is your decision. I have not done it and will not do it.

Console menu labels change from time to time. If a label differs, search the Console for the term in **bold**.

### 7.2 DLT registration (India)
1. Register MYOON as a **Principal Entity** on one operator DLT portal: Jio, Airtel, Vi, BSNL, or another. One registration is shared by all operators.
   - You need the business PAN, GST or incorporation proof, and an authorised signatory letter.
   - The portals charge a registration fee. That is your payment decision.
   - You receive a **PE ID** (Entity ID).
2. Register a **Header (Sender ID)**: 6 letters, for example `MYOONS`, category Transactional/Service-Implicit for OTP. The portal decides the exact category.
3. Register the **OTP content template**, for example:
   `{#var#} is your MYOON verification code. It expires in 5 minutes. Do not share it with anyone. - MYOON`
   You receive a **Template ID**.
4. In the Twilio Console, submit the India alphanumeric Sender ID registration with your PE ID, header and template details. Twilio says this takes about 10 business days.
5. Give me only the **non-secret** facts: the approved header text and the approved template text. Do not send the PE ID, SIDs or the token.

### 7.3 Enter credentials into Supabase (only after 7.1 and 7.2 are approved)
Go to Supabase Dashboard → project `wearnow-customer-dev` → **Authentication → Sign In / Providers → Phone**. Type the three Twilio values straight into the dashboard fields:
- Account SID
- Auth Token
- Message Service SID

Do not put them in any file, `.env`, screenshot, or chat. **Do not press Enable yet.** Tell me they are saved, and approve the switch-on separately.

## 8. Target settings

| Setting | Target | Where | Current | Supported on v2.199.0 |
|---|---|---|---|---|
| Phone provider | Enabled, **only after** 7.3 and approval | Providers → Phone | Off | Yes |
| SMS provider | Twilio | Providers → Phone | `twilio` (unconfigured) | Yes |
| Phone confirmations | Enabled | Providers → Phone | Enabled (verified) | Yes |
| SMS OTP expiry | **300** seconds | Providers → Phone → "SMS OTP Expiry" | Unknown (Supabase docs say the hosted default is 1 hour) | Yes |
| SMS OTP length | **6** | Providers → Phone → "SMS OTP Length" | Unknown (default 6) | Yes (6–10) |
| SMS message | The DLT template, with `{{ .Code }}` in place of `{#var#}`, character-for-character identical otherwise | Providers → Phone → "SMS Message" | Unknown | Yes |
| Resend cooldown | **60** seconds per number | `sms_max_frequency` (default 60 s; not always shown in the dashboard) | Default assumed. Test T-06 confirms it. | Yes |
| SMS send rate limit | Keep the default, about **30 per hour, project-wide** | Authentication → Rate Limits | Unknown | Yes |
| Token verification rate limit | Keep the default (per IP, per 5 minutes) | Authentication → Rate Limits | Unknown | Yes |
| Test phone numbers | One or two fake numbers mapped to fixed codes, with an expiry date | Providers → Phone → "Test Phone Numbers and OTPs" | None | Yes |
| CAPTCHA (Turnstile or hCaptcha) | **Recommended later.** It needs a frontend change, so it is out of scope here. | Authentication → Attack Protection | Unknown | Yes |

**Customer App impact (shared project):**
1. Turning phone on makes the customer app's existing phone login live, and it **creates customer accounts**. That is intended for customers, but it means real SMS cost from the customer side as well.
2. OTP expiry, length, template, cooldown and the hourly SMS cap are **shared**. A 6-digit code matches the customer app's six-box OTP screen.
3. One phone number equals one `auth.users` row across both apps. A customer who later becomes a seller is the same auth user, which is why seller access must come from store membership and not from sign-in alone.
4. Email and Google are separate toggles and are not touched.
5. Use a template that does not say "seller", so customers can receive it too. The example in 7.2 is neutral.

## 9. Security rules for the seller sign-in adapter (later stage)

- **Returning seller sign-in must not create accounts.** Call `supabase.auth.signInWithOtp({ phone, options: { shouldCreateUser: false } })`. Over REST, the field is `create_user: false`.
- **Watch for account enumeration.** With `shouldCreateUser: false`, Supabase refuses an unknown number with an error that says signups are not allowed. Phase 13B requires the screen to answer identically for known and unknown numbers. The adapter must map that refusal to the same "if this number is registered, a code was sent" response. T-01b checks this.
- **A verified OTP grants nothing by itself.** After `verifyOtp`, the portal must check, on the server through RLS or an RPC, that `auth.uid()` has an active seller identity and store membership with a role, before it shows any seller data. Until that stage exists, the portal must show "no seller access" to an authenticated non-seller.
- **No custom OTP code.** No generating codes, storing codes, or comparing codes in MYOON code. Supabase does all of that.
- **Secrets:** the Twilio Auth Token lives only in Supabase's dashboard. The website only ever holds the publishable key.
- **Abuse:** Twilio Geo permissions set to India only, Supabase rate limits, a 60 s cooldown, a 300 s expiry, test numbers with an expiry date, and CAPTCHA later.

## 10. Test plan (nothing has been run)

Run tests in this order:
- **Phase A:** Supabase **test phone numbers** (no SMS is sent, no cost).
- **Phase B:** one real SMS to the owner's own phone, **only with explicit approval**.

Tests can call the REST endpoints directly with the publishable key. The seller portal adapter does not exist yet.

| # | Case | Expected | Phase |
|---|---|---|---|
| T-01 | Valid test number, `create_user:false`, number not registered | Refused by Supabase. The adapter later shows the neutral message. | A |
| T-01b | Same, with a registered number | Code "sent" (test code). The response shape must not let the UI tell the two cases apart. | A |
| T-02 | OTP delivery to a real phone | SMS arrives from the DLT header with the exact template text | B |
| T-03 | Correct code | Session returned, with an access and a refresh token | A, then B |
| T-04 | Wrong code | Refused. No session. | A |
| T-05 | Code used after 300 s | Refused as expired | A |
| T-06 | Second request within 60 s | Refused with a rate-limit error. Allowed after 60 s. | A |
| T-07 | Code reused after success | Refused | A |
| T-08 | Session | `getUser()` returns the phone user. RLS sees `auth.uid()`. | A |
| T-09 | Logout | Refresh token revoked. A protected request fails afterwards. | A |
| T-10 | Signed-in non-seller | Gets no seller data (needs the membership stage) | Later |
| T-11 | Email login regression | Existing email sign-in still works | A |
| T-12 | Google login regression | Existing Google sign-in still works | A |
| T-13 | Customer app phone login | Still works with the 6-digit code and creates a customer account | A |

## 11. Configuration screenshots

**None taken.** No dashboard session was used in this stage. Once section 7.3 is done, capture these and save them in `docs/backend-learning/img/` with secrets blacked out:
1. Providers → Phone, with the SID and token fields covered
2. Rate Limits page
3. The Twilio Messaging Service Sender Pool, with SIDs covered

## 12. What remains

1. **Owner:** a Twilio account, plus the upgrade decision (paid)
2. **Owner:** DLT entity, header and template registration (paid portal fee), then Twilio India Sender ID registration
3. **Owner:** enter the credentials in the Supabase dashboard (7.3) and confirm without sharing them
4. **Owner approval:** switch the phone provider on, and apply 300 s, 6 digits, the template and test numbers
5. **Me:** run Phase A tests, then Phase B with approval, and update section 0
6. **Later stage (separate approval):**
   - seller-portal Supabase auth adapter with `shouldCreateUser:false`
   - seller membership and role check
   - CAPTCHA
   - an owner decision on whether the customer app should keep phone sign-up

## Sources
- [Twilio India SMS guidelines](https://www.twilio.com/en-us/guidelines/in/sms)
- [Twilio SMS pricing, India](https://www.twilio.com/en-us/sms/pricing/in)
- [Twilio Verify pricing](https://www.twilio.com/en-us/verify/pricing)
- [Twilio trial accounts](https://www.twilio.com/docs/usage/trials)
- [Supabase phone login](https://supabase.com/docs/guides/auth/phone-login)
- [Supabase Twilio guide](https://supabase.com/docs/guides/auth/phone-login/twilio)
- [Supabase phone settings (self-hosted reference for setting names)](https://supabase.com/docs/guides/self-hosting/self-hosted-phone-mfa)
- [Webex Interact: Textlocal closure](https://webexinteract.com/textlocal)
