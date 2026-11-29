# Screen 02 — Phone Number Login Implementation Report

**Date**: 25 October 2026  
**Implementation Destination**: `C:\Users\Tharun\customer_app`  
**Reference Project (Read-Only)**: `C:\Users\Tharun\WearNow-Development` (`frontend/lib/features/auth/presentation/screens/phone_login_screen.dart`)  
**Design Reference**: `C:\Users\Tharun\WN_UI`  

---

## 1. Executive Summary

Screen 02 — **Phone Number Login** has been implemented in `customer_app` strictly following the screen-by-screen strategy. It reproduces the design patterns and frontend interactions from the legacy Flutter project while improving maintainability, modularity, accessibility, input ergonomics, and code architecture.

### Scope Integrity
- **Implemented ONLY Screen 02**: `PhoneLoginScreen`, `PhoneField`, and `PhoneValidator`.
- **Frontend-Only**: No connection to Firebase, Supabase, Twilio, or live SMS gateways.
- **Preview Honesty**: Tapping "Send OTP" with a valid number displays a development-preview notice and navigates to the prepared `/login/otp` route placeholder with the typed phone number query parameter.
- **Preserved Existing Work**: All 36 tests from Screen 01 remain passing; 33 new tests were added for Screen 02, bringing the total suite to **69 passing tests** (100% pass rate).
- **Static Analysis**: `flutter analyze` completed with **0 warnings and 0 errors**.
- **Android Emulator Verification**: Verified on `WearNow_Pixel_8_API_36` (`emulator-5554`) with physical screenshots captured in multiple states.

---

## 2. Architecture & File Structure

The implementation follows a clean, feature-first structure:

```
lib/
├── app/
│   └── routes.dart                                   # Added /login/phone and prepared /login/otp
├── core/
│   ├── config/app_config.dart                        # Configurable brand, routes, country code
│   └── theme/                                        # AppColors, AppTypography, AppTheme
├── features/
│   └── auth/
│       ├── domain/
│       │   ├── auth_state.dart                       # AuthInitial, AuthLoading, AuthPreviewNotice, AuthError
│       │   ├── models/auth_user.dart                 # Pure domain user model
│       │   ├── repositories/auth_repository.dart     # Abstract auth contract
│       │   └── validators/
│       │       └── phone_validator.dart              # CountryCodeConfig, PhoneValidator, PhoneInputFormatter
│       └── presentation/
│           ├── providers/
│           │   └── auth_provider.dart                # Riverpod AuthController (sendOtp, loginWithGoogle)
│           ├── screens/
│           │   ├── login_welcome_screen.dart         # Screen 01 (connects to /login/phone)
│           │   └── phone_login_screen.dart           # Screen 02 Phone Login
│           └── widgets/
│               ├── auth_header.dart                  # Reused Screen 01 title/subtitle widget
│               ├── phone_field.dart                  # Reusable country badge + input + animated error
│               └── primary_auth_button.dart          # Reused 56dp primary button
test/
├── app_test.dart                                     # End-to-end routing test
├── features/
│   └── auth/
│       ├── domain/validators/
│       │   └── phone_validator_test.dart             # 11 unit tests for normalization & validation
│       └── presentation/screens/
│           └── phone_login_screen_test.dart          # 21 widget tests for UI, input, errors, keyboard
└── integration_test/
    └── app_start_test.dart                           # Integration tests including phone login transition
```

---

## 3. UI/UX Design & Interactions

### 3.1 Visual Elements & Tokens
- **Theme**: Deep Purple primary (`#5B21B6`), Coral accent (`#FF6B4A`), subtle neutral background (`#FAFAFA`).
- **Typography**: Plus Jakarta Sans (`w800` 30px title, `w400` 15px subtitle, `w600` 11px uppercase field label).
- **App Bar**: Clean, transparent app bar with a dedicated `48×48 dp` back button with accessible tooltip (`"Back to welcome"`).
- **Country Code Prefix**: Configurable `CountryCodeConfig` badge (`🇮🇳 +91`) with rounded lavender background, soft purple border, and vertical divider.
- **Phone Input Field**:
  - Outlined container with `12 dp` border radius.
  - Active focus border uses primary purple (`#5B21B6`, 2 dp width).
  - Error state transforms border to error red (`#DC2626`).
  - Clear button (`✕`) appears automatically when text is non-empty, with `48×48 dp` hit target and accessible label (`"Clear mobile number"`).
- **Inline Validation Error**:
  - Smooth animated height and fade transition (`200 ms`, `Curves.easeOutCubic`).
  - Includes an error icon (`Icons.error_outline_rounded`) and accessible live semantics (`LiveRegionMode.polite`).
- **Submit Button ("Send OTP")**:
  - Full-width `56 dp` primary button with `14 dp` border radius.
  - Disabled state: muted purple (`#DDD6FE`) with white text and `0.6` opacity.
  - Enabled state: `#5B21B6` with gentle press-down scale feedback (`0.97`).
  - Loading state: displays a centered `20 dp` white `CircularProgressIndicator`.

### 3.2 Responsive & Keyboard Handling
- Wrapped in `LayoutBuilder`, `SingleChildScrollView`, and `IntrinsicHeight` inside `SafeArea` to guarantee zero `RenderFlex` overflow errors across small screens (`320×480`), landscape (`640×360`), tall devices (`412×915`), and virtual keyboard insets (tested up to `300 dp`).
- Tap-away dismissal: tapping anywhere on the background dismisses the software keyboard.
- Drag dismissal: dragging the scroll view dismisses the software keyboard (`keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag`).

---

## 4. Validation Rules & Ergonomics

The validation logic is isolated in [`phone_validator.dart`](file:///C:/Users/Tharun/customer_app/lib/features/auth/domain/validators/phone_validator.dart):

1. **Configurable Region**:
   - Encapsulated in `CountryCodeConfig` (defaults to India: `code: '+91'`, `flagEmoji: '🇮🇳'`, `requiredLength: 10`, `allowedStartingDigits: {'6', '7', '8', '9'}`).
2. **Input Sanitization**:
   - Strips non-digit characters (`PhoneInputFormatter`).
   - Limits input length strictly to 10 digits.
   - Trims and normalizes pasted numbers safely (e.g. `+91 98765-43210` pasted automatically normalizes to `9876543210`).
3. **User-Friendly Validation Feedback**:
   - Does **not** yell at the user before they interact or while typing the first few digits.
   - Automatically validates when the 10th digit is typed, or on blur, or on submit.
   - Informative error messages:
     - Empty: `"Please enter your mobile number"`
     - Too short: `"Mobile number must be 10 digits"`
     - Invalid start digit: `"Indian mobile numbers must start with 6, 7, 8, or 9"`

---

## 5. Navigation & Contracts

- **Screen 01 Entry**: Tapping "Continue with Phone" on `LoginWelcomeScreen` invokes `context.push(AppRoutes.loginPhone)`.
- **Screen 02 Back**: Tapping the back button invokes `context.pop()`, smoothly returning to `LoginWelcomeScreen`.
- **Screen 02 Forward (OTP Hand-off)**:
  - Invokes `AuthController.sendOtp(phone)`.
  - In development preview mode, returns `AuthPreviewNotice` explaining that live SMS is disabled.
  - Shows an informative SnackBar.
  - Navigates to `/login/otp?phone=+919876543210`, passing the typed phone number cleanly to Screen 03.

---

## 6. Verification Results

### 6.1 Static Analysis
```text
$ flutter analyze
Analyzing customer_app...
No issues found! (ran in 14.2s)
```

### 6.2 Unit & Widget Tests
```text
$ flutter test
00:05 +69: All tests passed!
```
- **36 tests** from Screen 01 and core app navigation (preserved).
- **11 unit tests** in `phone_validator_test.dart` (normalization, length checks, starting digits, formatting).
- **21 widget tests** in `phone_login_screen_test.dart` (rendering, typing, clearing, validation blur/submit, keyboard insets, multi-viewport responsiveness).
- **1 integration test** in `integration_test/app_start_test.dart`.

### 6.3 Android Emulator Verification
Verified on `WearNow_Pixel_8_API_36` (`emulator-5554`):
1. **Initial Screen**: Renders header, country badge `🇮🇳 +91`, empty input field, disabled "Send OTP" button.
2. **Keyboard Open**: Tapping the input opens the soft numeric keypad without layout overflow.
3. **Invalid Input Error**: Entering an invalid starting digit (e.g. `5123456789`) immediately presents the inline validation error.
4. **Valid Input & Clear Button**: Entering `9876543210` enables the primary "Send OTP" button; clear button `✕` resets the field.
5. **Preview OTP Notice & Navigation**: Tapping "Send OTP" displays the development notice and navigates to the prepared `/login/otp` placeholder with target `+919876543210`.
6. **Back Navigation**: Tapping back returns to Phone Login, and tapping back again returns to Login / Welcome.
