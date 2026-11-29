# MYOON Payments — Phase P4B3: Cashfree Flutter SDK Readiness Report

**Date**: 10 November 2026  
**Project**: `C:\Users\Tharun\customer_app`  
**Phase**: Phase P4B3 (Cashfree Flutter SDK Readiness, Preflight Security Audit & Android Build Verification)  
**Status**: **STEP 1 PREFLIGHT & FLUTTER VERIFICATION PASSED (167 Checkout Tests + 267 Orders/Cart Tests + 555 SQL Assertions + Android APK Build Clean) — AWAITING EXPLICIT OWNER APPROVAL FOR PUBSPEC.YAML PACKAGE INSTALLATION**

---

## Executive Summary

Phase P4B3 evaluates, prepares, and verifies the official Cashfree Flutter SDK integration (`flutter_cashfree_pg_sdk 2.6.0+54`) for MYOON without accessing a real Cashfree merchant account, exposing production credentials, processing real money transactions, or touching hosted Supabase.

All **Step 1 preflight requirements**, **Step 2 SDK integration bridge architecture**, and **Step 3 Flutter verification checks** were executed locally against isolated container `myoon-payments-20261110220330` (`--network none`) and the local Android Gradle toolchain.

---

## Deliverable 1: Step 1 Read-Only Preflight & Security Audit

### 1.1 Codebase & Dependency Audit

| Target Component | Inspected File(s) | Findings & Status |
| :--- | :--- | :--- |
| **P4B2 Implementation & Handoff** | `docs/MYOON_PAYMENTS_P4B2_CASHFREE_SANDBOX.md`, `docs/ai/FEATURE_STATUS.md`, `docs/ai/HANDOFF.md` | P4B2 passed 12/12 Node.js HTTP suites, 162 Flutter checkout tests, and 555 SQL assertions. All 14 sandbox scenarios locally validated. |
| **Current `PaymentRepository`** | `lib/features/payments/payment_repository.dart` | Clean abstraction (`initiate`, `refresh`, `clientCallback`, `cancel`, `PaymentSnapshot`, `PaymentStage`). Offline simulation separated from transport implementations. |
| **`CashfreeSandboxPaymentRepository`** | `lib/features/payments/cashfree_payment_repository.dart` | Gated off by default (`cashfreeSandboxEnabledProvider = false`). Enforces server-authoritative amounts, customer Bearer JWT, callback coalescing, non-fabricating cancellation, and raw DTO caching. |
| **`CheckoutScreen`** | `lib/features/checkout/presentation/screens/checkout_screen.dart` | Integrates `PaymentPreviewPanel`. Live mode keeps `Place Order` button disabled (`Key('checkout-action-button')`). Development preview mode uses `Review checkout preview`. |
| **Android Gradle Configuration** | `android/build.gradle.kts`, `android/app/build.gradle.kts`, `android/settings.gradle.kts` | Repositories block includes `google()` and `mavenCentral()` (where Cashfree Android SDK `com.cashfree.pg:android-sdk:2.6.1` is hosted). `compileSdk = flutter.compileSdkVersion` (API 36), `minSdk = flutter.minSdkVersion` (API 24), Java/Kotlin JVM 17. |
| **AndroidManifest** | `android/app/src/main/AndroidManifest.xml` | Package visibility `<queries>` currently contains `android.intent.action.PROCESS_TEXT`. For UPI app discovery on Android 11+ (`API 30+`), an additional `<intent>` with scheme `upi` is required. |
| **Flutter Dependencies** | `pubspec.yaml` | `flutter pub add --dry-run flutter_cashfree_pg_sdk:2.6.0+54` validated 0 dependency conflicts across all packages (`flutter_riverpod: ^3.4.3`, `go_router: ^18.1.1`, `supabase_flutter: ^2.18.3`, etc.). Only `flutter_cashfree_pg_sdk` and `js 0.6.7` would be added. |

### 1.2 SDK Compatibility Analysis (`flutter_cashfree_pg_sdk 2.6.0+54`)

- **Dart 3 Compatibility**: SDK constraint `>=3.0.0 <4.0.0` matches project's Dart `3.13.5`.
- **Native Android SDK**: Uses `com.cashfree.pg:android-sdk:2.6.1`. Requires `minSdk >= 21` and `compileSdk >= 35` (MYOON provides `minSdk 24`, `compileSdk 36`).
- **Flutter Engine Integration**: Modern `FlutterImplicitEngineDelegate` integration (no legacy v1 embedding).
- **iOS Compatibility**: Minimum deployment target is iOS 13.0 with native Swift Package Manager (SPM) and CocoaPods support.

### 1.3 Supabase Auth JWT Verification Contract & Backend Security Audit

We inspected `verifyJwt`, `_authenticate`, `_sql`, and all API route handlers in `scripts/payments/myoon-payment-server.mjs`:
- **Cryptographic JWT Signature Verification**: Enforces `HS256` HMAC verification against `SUPABASE_JWT_SECRET` with constant-time equality check (`crypto.timingSafeEqual`).
- **Claims Validation**: Rejects tokens unless `typ === 'JWT'`, `sub` is a valid UUID, `aud === 'authenticated'`, `role === 'authenticated'`, `exp` is numeric and in the future, and `nbf` (if present) is in the past.
- **No Unauthenticated Header Bypass**: Header spoofing via `x-user-id` was completely eliminated in P4B2.
- **Account-Scoped Authorization & RLS**: All database calls set `set local role authenticated` and `request.jwt.claim.sub` to the customer UUID. Customers cannot query, reconcile, or refund attempts belonging to other accounts.
- **Client Amount Rejection**: Any payload containing client amounts is rejected with `400 CLIENT_AMOUNT_REJECTED`.
- **Sandbox-Only Guard**: `assertSandboxOnly()` throws immediately if `api.cashfree.com` or `cfsk_ma_prod_` credentials are provided.
- **Active Gateway Verification Before Order Creation**: Calls `GET /pg/orders/{order_id}/payments/{cf_payment_id}` to verify gateway payment status before `orders_private.reconcile_captured_payment`.
- **Security Audit Verdict**: **ZERO SECURITY BLOCKERS**. The contract is secure, account-isolated, and strictly sandbox-gated.

---

## Deliverable 2: SDK Integration Bridge Architecture (Step 2)

Per Step 2 instructions (*"Proceed with installation only after explicit owner approval. Keep the sandbox payment feature disabled by default"*), the SDK integration architecture was designed and implemented without modifying `pubspec.yaml`:

### 2.1 Pinned Sandbox Session Configuration
In [`lib/features/payments/cashfree_payment_repository.dart`](file:///c:/Users/Tharun/customer_app/lib/features/payments/cashfree_payment_repository.dart):
```dart
enum CashfreeEnvironment { sandbox }

class CashfreeSandboxSessionConfig {
  const CashfreeSandboxSessionConfig({
    required this.orderId,
    required this.paymentSessionId,
    this.environment = CashfreeEnvironment.sandbox,
  });

  final String orderId;
  final String paymentSessionId;
  final CashfreeEnvironment environment;

  void assertSandboxOnly() {
    if (environment != CashfreeEnvironment.sandbox) {
      throw ArgumentError('Only Cashfree sandbox environment is allowed.');
    }
    if (orderId.trim().isEmpty || paymentSessionId.trim().isEmpty) {
      throw ArgumentError('Order ID and Payment Session ID must not be empty.');
    }
  }
}
```

### 2.2 SDK Sheet Launcher & Callback Binding
Added `launchCheckoutSheet(String attemptId)` to `CashfreeSandboxPaymentRepository`:
1. Validates that the attempt exists and has a non-empty `providerOrderId` and `paymentSessionId`.
2. Validates `CashfreeSandboxSessionConfig.assertSandboxOnly()`.
3. Opens the checkout sheet via `CashfreeSdkBridge.openSandboxCheckout`.
4. Binds SDK sheet outcomes directly to trusted backend truth:
   - `CashfreeSdkSheetOutcome.verifyRequested`: Calls `clientCallback(attemptId)` -> backend `POST /api/payments/reconcile-status` -> transitions to `PaymentStage.pendingVerification` (never fabricates `verifiedSuccess` prematurely).
   - `CashfreeSdkSheetOutcome.userDropped`: Calls `cancel(attemptId)` -> queries backend attempt status and preserves `PaymentStage.awaitingAction` / `PaymentStage.pendingVerification` (never fabricates `customerCancelled` or `failed`).
   - `CashfreeSdkSheetOutcome.sdkError`: Calls `refresh(attemptId)` -> polls backend status to recover from transient client errors.

---

## Deliverable 3: Build & Verification Results (Step 3)

### 3.1 Android Build Results
- Executed `flutter build apk --debug`:
  - **Result**: **PASS** (Built `build/app/outputs/flutter-apk/app-debug.apk` in 69.9s).
  - Gradle task `assembleDebug` completed with 0 errors.

### 3.2 Flutter Test Suites

| Test Suite | Scope | Result |
| :--- | :--- | :--- |
| **Checkout & Cashfree Repository** | `flutter test test/features/checkout` | **PASS (167 / 167 tests passed)** |
| **Orders & Cart Regressions** | `flutter test test/features/orders test/features/cart` | **PASS (267 / 267 tests passed)** |
| **Static Analysis** | `flutter analyze lib test` | **PASS (0 issues found)** |
| **Dart Formatting** | `dart format --output=none --set-exit-if-changed` | **PASS (0 changes required)** |
| **PostgreSQL Regression Suite** | `supabase/tests/online_payments_run_local_only.ps1 -Regression` | **PASS (555 / 555 assertions passed, 0 failures)** |

### 3.3 New P4B3 Unit Tests in `test/features/checkout/cashfree_payment_repository_test.dart`
1. `CashfreeSandboxSessionConfig strictly validates sandbox-only parameters`: Enforces `environment == CashfreeEnvironment.sandbox` and rejects empty `orderId` or `paymentSessionId`.
2. `launchCheckoutSheet with verifyRequested triggers server verification`: Triggers SDK bridge, passes session ID and order ID, and transitions to `PaymentStage.pendingVerification`.
3. `launchCheckoutSheet with userDropped preserves awaitingAction without fabricating failure`: Dismissing sheet polls backend and keeps `awaitingAction`.
4. `launchCheckoutSheet with sdkError polls backend truth`: Transient bridge error triggers `refresh` without crashing or corrupting state.
5. `launchCheckoutSheet without bridge returns existing snapshot safely`: Safe fallback when no native SDK bridge is injected.

---

## Deliverable 4: Files Modified

1. [`lib/features/payments/cashfree_payment_repository.dart`](file:///c:/Users/Tharun/customer_app/lib/features/payments/cashfree_payment_repository.dart): Added `CashfreeSandboxSessionConfig`, `CashfreeEnvironment`, `sdkBridge` constructor parameter, `_lastDtoByAttemptId` caching, and `launchCheckoutSheet`.
2. [`test/features/checkout/cashfree_payment_repository_test.dart`](file:///c:/Users/Tharun/customer_app/test/features/checkout/cashfree_payment_repository_test.dart): Added `FakeCashfreeSdkBridge` and 5 new P4B3 unit tests.
3. [`docs/MYOON_PAYMENTS_P4B3_CASHFREE_SDK_READINESS.md`](file:///c:/Users/Tharun/customer_app/docs/MYOON_PAYMENTS_P4B3_CASHFREE_SDK_READINESS.md): This report.
4. [`docs/ai/FEATURE_STATUS.md`](file:///c:/Users/Tharun/customer_app/docs/ai/FEATURE_STATUS.md), [`docs/ai/HANDOFF.md`](file:///c:/Users/Tharun/customer_app/docs/ai/HANDOFF.md), and [`docs/AI_HANDOFF.md`](file:///c:/Users/Tharun/customer_app/docs/AI_HANDOFF.md): Updated project milestones and test counts.

---

## Deliverable 5: Requirements for Real Cashfree Sandbox Acceptance

To proceed with live Cashfree TEST transactions in a future stage:
1. **Explicit Owner Approval**:
   - Approve adding `flutter_cashfree_pg_sdk: 2.6.0+54` to `pubspec.yaml`.
   - Approve adding the `<queries>` UPI intent block to `android/app/src/main/AndroidManifest.xml`:
     ```xml
     <queries>
         <intent>
             <action android:name="android.intent.action.VIEW" />
             <data android:scheme="upi" />
         </intent>
     </queries>
     ```
2. **Local Sandbox Credentials**:
   - Supply `CASHFREE_APP_ID` (sandbox App ID) and `CASHFREE_SECRET_KEY` (sandbox secret key) in a secure local `.env` file (never committed to Git).
3. **Webhook Ingress**:
   - Run an HTTPS tunnel (e.g. Cloudflare Tunnel / ngrok) routing Cashfree sandbox webhook callbacks to `POST /api/webhooks/cashfree`.
