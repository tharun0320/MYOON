// LOCAL TEST TOOLING ONLY. End-to-End Cashfree Sandbox Preparation & Acceptance Suite.
// Covers all 14 Stage 4 scenarios and Stage 1-2 security/recovery invariants.
import fs from 'node:fs';
import path from 'node:path';
import { generateKeyPairSync } from 'node:crypto';
import { CashfreeMockServer } from './cashfree-mock-server.mjs';
import {
  MyoonPaymentServer,
  paiseToRupeesDecimal,
  rupeesDecimalToPaise,
  extractJson,
  signTestJwt,
  verifyJwt,
  assertSandboxOnly,
  MOCK_JWT_SECRET,
} from './myoon-payment-server.mjs';
import { spawnSync } from 'node:child_process';
import assert from 'node:assert';

function getContainerName() {
  const containerFile = path.resolve('artifacts/online_payments/container.txt');
  if (fs.existsSync(containerFile)) {
    return fs.readFileSync(containerFile, 'utf8').trim();
  }
  return 'myoon-payments-20261110220330';
}

const CONTAINER = getContainerName();
const USER_A = '00000000-0000-0000-0000-00000000ad77';
const USER_B = '00000000-0000-0000-0000-00000000ad78';

const JWT_USER_A = signTestJwt({ sub: USER_A });
const JWT_USER_B = signTestJwt({ sub: USER_B });
const JWT_EXPIRED = signTestJwt({ sub: USER_A }, MOCK_JWT_SECRET, -100);
const JWT_ANON_ROLE = signTestJwt({ sub: USER_A, role: 'anon' });
const JWT_WRONG_AUD = signTestJwt({ sub: USER_A, aud: 'other' });

function sql(query, asUser = null) {
  let sqlCmd = query;
  if (asUser) {
    sqlCmd = `begin; set local role authenticated; select set_config('request.jwt.claim.sub', '${asUser}', true); select set_config('request.jwt.claim.role', 'authenticated', true); ${query}; commit;`;
  }
  const r = spawnSync(
    'docker',
    [
      '--context',
      'desktop-linux',
      'exec',
      '-i',
      CONTAINER,
      'psql',
      '-h',
      '/var/run/postgresql',
      '-U',
      'postgres',
      '-d',
      'postgres',
      '-At',
      '-v',
      'ON_ERROR_STOP=1',
    ],
    { input: sqlCmd, encoding: 'utf8', windowsHide: true }
  );
  if (r.status !== 0) throw new Error(`SQL Error: ${r.stderr || r.stdout}`);
  return r.stdout.trim();
}

function resetFixtures(stockQuantity = 10) {
  const reseed = `
    truncate public.orders cascade;
    truncate public.checkout_quotes cascade;
    truncate public.payment_attempts cascade;
    truncate orders_private.payment_webhooks cascade;
    delete from public.cart_lines;
    delete from public.customer_carts;
    update public.product_offers set stock_quantity = ${stockQuantity}, in_stock = (${stockQuantity} > 0) where id = 'gate-c-010-offer';

    insert into public.customer_addresses (
      id, user_id, recipient_name, contact_mobile, line1, line2, city, state, postal_code, label, is_default
    ) values (
      'c0100000-0000-4000-8000-000000000008', '00000000-0000-0000-0000-00000000ad77',
      'User A', '9999999999', 'Line 1', null, 'Chennai', 'Tamil Nadu', '600018', 'home', true
    ) on conflict (id) do nothing;

    insert into public.customer_carts (id, user_id, store_id)
    values ('c0100000-0000-4000-8000-000000000009', '00000000-0000-0000-0000-00000000ad77', 'gate-c-010-store')
    on conflict (id) do nothing;

    insert into public.cart_lines (id, cart_id, user_id, offer_id, product_id, variant_id, quantity, observed_price_paise)
    values ('c0100000-0000-4000-8000-000000000010', 'c0100000-0000-4000-8000-000000000009',
            '00000000-0000-0000-0000-00000000ad77', 'gate-c-010-offer', 'gate-c-010-product', null, 1, 150000)
    on conflict (id) do nothing;
  `;
  sql(reseed);
}

function issueQuoteForUserA() {
  const quoteSql = `select public.checkout_quote('gate-c-010-store', 'c0100000-0000-4000-8000-000000000008', gen_random_uuid());`;
  return extractJson(sql(quoteSql, USER_A)).quote_id;
}

async function run() {
  console.log('========================================================================');
  console.log('MYOON Payments Phase P4B2: Cashfree Sandbox Acceptance & Recovery Suite');
  console.log(`Using Database Container: ${CONTAINER}`);
  console.log('========================================================================');

  // Suite 1: Decimal <-> Paise Conversion & Sandbox-Only Production Guard
  console.log('\n--- 1. Exact Integer-Paise <-> Decimal Conversion & Sandbox Guard ---');
  assert.strictEqual(paiseToRupeesDecimal(150000n), '1500.00');
  assert.strictEqual(paiseToRupeesDecimal(150001n), '1500.01');
  assert.strictEqual(paiseToRupeesDecimal(99n), '0.99');
  assert.strictEqual(paiseToRupeesDecimal(5n), '0.05');
  assert.strictEqual(rupeesDecimalToPaise('1500.00'), 150000n);
  assert.strictEqual(rupeesDecimalToPaise('1500.01'), 150001n);
  assert.strictEqual(rupeesDecimalToPaise('0.99'), 99n);
  assert.strictEqual(rupeesDecimalToPaise('1500'), 150000n);
  assert.throws(() => rupeesDecimalToPaise('invalid.abc'), /Invalid rupee decimal/);
  assert.throws(
    () => assertSandboxOnly('https://api.cashfree.com/pg', 'TEST_ID', 'TEST_SECRET'),
    /Production Cashfree URL/
  );
  assert.throws(
    () => assertSandboxOnly('https://sandbox.cashfree.com/pg', 'TEST_ID', 'cfsk_ma_prod_12345'),
    /Production Cashfree credentials/
  );
  assert.doesNotThrow(() =>
    assertSandboxOnly('https://sandbox.cashfree.com/pg', 'TEST_ID', 'cfsk_ma_test_12345')
  );
  console.log('PASS: Exact decimal conversion & Sandbox-Only guard verified.');

  // Suite 2: Supabase Auth JWT Contract Verification (HS256, RS256, Key Rotation, Fail-Closed)
  console.log('\n--- 2. Supabase Auth JWT Contract Verification ---');
  assert.ok(verifyJwt(JWT_USER_A) !== null, 'Valid authenticated JWT decodes');
  assert.strictEqual(verifyJwt(JWT_USER_A).sub, USER_A);
  assert.strictEqual(verifyJwt(JWT_EXPIRED), null, 'Expired JWT rejected');
  assert.strictEqual(verifyJwt(JWT_ANON_ROLE), null, 'Anon role JWT rejected');
  assert.strictEqual(verifyJwt(JWT_WRONG_AUD), null, 'Wrong audience JWT rejected');
  assert.strictEqual(verifyJwt('invalid.token.here'), null, 'Malformed JWT rejected');
  assert.strictEqual(verifyJwt(JWT_USER_A + 'tamper'), null, 'Tampered signature rejected');

  // RS256 Asymmetric Key Verification & Key Rotation (kid)
  const rsaKey1 = generateKeyPairSync('rsa', {
    modulusLength: 2048,
    publicKeyEncoding: { type: 'spki', format: 'pem' },
    privateKeyEncoding: { type: 'pkcs8', format: 'pem' },
  });
  const rsaKey2 = generateKeyPairSync('rsa', {
    modulusLength: 2048,
    publicKeyEncoding: { type: 'spki', format: 'pem' },
    privateKeyEncoding: { type: 'pkcs8', format: 'pem' },
  });

  const rsaJwt1 = signTestJwt({ sub: USER_A }, rsaKey1.privateKey, 3600, { algorithm: 'RS256', kid: 'rsa-key-1' });
  const rsaJwt2 = signTestJwt({ sub: USER_B }, rsaKey2.privateKey, 3600, { algorithm: 'RS256', kid: 'rsa-key-2' });

  // Single RS256 key verification
  const decRsa1 = verifyJwt(rsaJwt1, rsaKey1.publicKey, { algorithm: 'RS256' });
  assert.ok(decRsa1 !== null);
  assert.strictEqual(decRsa1.sub, USER_A);

  // Key rotation map verification
  const keysMap = {
    'rsa-key-1': rsaKey1.publicKey,
    'rsa-key-2': rsaKey2.publicKey,
  };
  const decRot1 = verifyJwt(rsaJwt1, keysMap, { algorithm: 'RS256' });
  assert.ok(decRot1 !== null && decRot1.sub, USER_A);
  const decRot2 = verifyJwt(rsaJwt2, keysMap, { algorithm: 'RS256' });
  assert.ok(decRot2 !== null && decRot2.sub, USER_B);

  // Unknown kid in rotation map fails closed
  const unknownKidJwt = signTestJwt({ sub: USER_A }, rsaKey1.privateKey, 3600, { algorithm: 'RS256', kid: 'unknown-kid' });
  assert.strictEqual(verifyJwt(unknownKidJwt, keysMap, { algorithm: 'RS256' }), null, 'Unknown kid rejected');

  // Algorithm confusion defense: RS256 token against HS256 expected -> rejected
  assert.strictEqual(verifyJwt(rsaJwt1, MOCK_JWT_SECRET, { algorithm: 'HS256' }), null, 'Algorithm confusion RS256->HS256 rejected');
  // Algorithm confusion defense: HS256 token against RS256 expected -> rejected
  assert.strictEqual(verifyJwt(JWT_USER_A, rsaKey1.publicKey, { algorithm: 'RS256' }), null, 'Algorithm confusion HS256->RS256 rejected');

  // Issuer enforcement (iss)
  const issJwt = signTestJwt({ sub: USER_A, iss: 'https://test-auth.myoon.in' });
  assert.ok(verifyJwt(issJwt, MOCK_JWT_SECRET, { issuer: 'https://test-auth.myoon.in' }) !== null, 'Matching issuer accepted');
  assert.strictEqual(verifyJwt(issJwt, MOCK_JWT_SECRET, { issuer: 'https://other-auth.myoon.in' }), null, 'Mismatched issuer rejected');

  // Not-before (nbf) enforcement
  const nbfFutureJwt = signTestJwt({ sub: USER_A, nbf: Math.floor(Date.now() / 1000) + 120 });
  assert.strictEqual(verifyJwt(nbfFutureJwt), null, 'Future nbf token rejected');

  console.log('PASS: Supabase Auth JWT contract (HS256, RS256, kid rotation, alg confusion defense, issuer, exp, nbf) verified.');

  resetFixtures();

  const cfMock = new CashfreeMockServer(58401);
  const myoonServer = new MyoonPaymentServer({
    port: 58402,
    cashfreeGatewayUrl: 'http://127.0.0.1:58401',
    containerName: CONTAINER,
    apiVersion: '2025-01-01',
  });

  await cfMock.start();
  await myoonServer.start();
  console.log('Mock Cashfree Sandbox running on 58401. MYOON backend running on 58402 (API v2025-01-01).');

  try {
    const quoteId1 = issueQuoteForUserA();
    const reqId1 = '11111111-2222-4333-8444-555555555501';

    // Suite 3: Authentication Enforcement, Spoofing Defense & Client Amount Rejection
    console.log('\n--- 3. JWT Enforcement, Header Spoofing Defense & Client Amount Rejection ---');
    // Unauthenticated x-user-id spoofing must be rejected
    const spoofRes = await fetch('http://127.0.0.1:58402/api/payments/create-order', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'x-user-id': USER_A,
      },
      body: JSON.stringify({ quote_id: quoteId1, request_id: reqId1 }),
    });
    assert.strictEqual(spoofRes.status, 401, 'Raw x-user-id without Bearer JWT must be rejected with 401');

    // Anon JWT rejected
    const anonRes = await fetch('http://127.0.0.1:58402/api/payments/create-order', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'Authorization': `Bearer ${JWT_ANON_ROLE}`,
      },
      body: JSON.stringify({ quote_id: quoteId1, request_id: reqId1 }),
    });
    assert.strictEqual(anonRes.status, 401, 'Anon role JWT rejected with 401');

    // Client-supplied amount rejected
    const clientAmtRes = await fetch('http://127.0.0.1:58402/api/payments/create-order', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'Authorization': `Bearer ${JWT_USER_A}`,
      },
      body: JSON.stringify({ quote_id: quoteId1, request_id: reqId1, amount_paise: 100 }),
    });
    assert.strictEqual(clientAmtRes.status, 400, 'Client-supplied amount_paise rejected with 400');
    console.log('PASS: Unauthenticated x-user-id spoofing, anon tokens, and client-supplied amounts rejected.');

    // Suite 4: Order Creation, Lost Network Response Replay & Partial-Crash Recovery
    console.log('\n--- 4. Order Creation, Lost Network Response & Partial-Crash Recovery ---');
    // 4a. Simulate partial crash: DB attempt created in awaiting_provider_order, before provider attached
    sql(`select public.payment_attempt_create('${quoteId1}'::uuid, '${reqId1}'::uuid, 'cashfree');`, USER_A);
    const preAttachStatus = sql(`select status, coalesce(provider_order_id, 'NULL') from public.payment_attempts where request_id = '${reqId1}'::uuid;`);
    assert.ok(preAttachStatus.includes('awaiting_provider_order|NULL'), 'Attempt starts in awaiting_provider_order');

    // Client retries create-order after lost response / crash -> server completes Cashfree order & attaches session!
    const createRes = await fetch('http://127.0.0.1:58402/api/payments/create-order', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'Authorization': `Bearer ${JWT_USER_A}`,
      },
      body: JSON.stringify({ quote_id: quoteId1, request_id: reqId1 }),
    });
    assert.strictEqual(createRes.status, 200);
    const orderData = await createRes.json();
    assert.ok(orderData.attempt_id);
    assert.ok(orderData.provider_order_id.startsWith('cf_ord_'));
    assert.ok(orderData.payment_session_id.startsWith('session_'));
    assert.strictEqual(orderData.amount_paise, '160000');
    assert.strictEqual(orderData.status, 'pending_customer_action');

    // 4b. Subsequent retry with same request_id returns idempotent replay without recreating
    const replayRes = await fetch('http://127.0.0.1:58402/api/payments/create-order', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'Authorization': `Bearer ${JWT_USER_A}`,
      },
      body: JSON.stringify({ quote_id: quoteId1, request_id: reqId1 }),
    });
    assert.strictEqual(replayRes.status, 200);
    const replayData = await replayRes.json();
    assert.strictEqual(replayData.attempt_id, orderData.attempt_id);
    assert.strictEqual(replayData.payment_session_id, orderData.payment_session_id);
    assert.strictEqual(replayData.idempotent_replay, true);
    console.log('PASS: Order creation, partial-crash attachment recovery, and lost-response idempotent replay verified.');

    // Suite 5: Account Isolation
    console.log('\n--- 5. Account Isolation Across All Customer Endpoints ---');
    const statusB = await fetch(`http://127.0.0.1:58402/api/payments/status/${orderData.attempt_id}`, {
      headers: { 'Authorization': `Bearer ${JWT_USER_B}` },
    });
    assert.strictEqual(statusB.status, 404, 'User B blocked from User A status');

    const reconB = await fetch(`http://127.0.0.1:58402/api/payments/reconcile-status/${orderData.attempt_id}`, {
      method: 'POST',
      headers: { 'Authorization': `Bearer ${JWT_USER_B}` },
    });
    assert.strictEqual(reconB.status, 404, 'User B blocked from reconciling User A attempt');

    const stealQuoteRes = await fetch('http://127.0.0.1:58402/api/payments/create-order', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'Authorization': `Bearer ${JWT_USER_B}`,
      },
      body: JSON.stringify({
        quote_id: quoteId1,
        request_id: '11111111-2222-4333-8444-555555555599',
      }),
    });
    assert.strictEqual(stealQuoteRes.status, 403, 'User B blocked from creating payment on User A quote');
    console.log('PASS: Strict account isolation verified across status, reconciliation, and order creation.');

    // Suite 6: Customer Closes Payment Sheet & Payment Pending (No Premature Failure/Cancellation)
    console.log('\n--- 6. Customer Closes Sheet (USER_DROPPED) & Payment Pending ---');
    // 6a. Simulate USER_DROPPED webhook when customer closes payment sheet
    const dropGen = await fetch('http://127.0.0.1:58401/mock/generate-webhook', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        order_id: orderData.provider_order_id,
        type: 'PAYMENT_USER_DROPPED_WEBHOOK',
        force_new_payment: true,
      }),
    });
    const dropData = await dropGen.json();
    const dropRes = await fetch('http://127.0.0.1:58402/api/webhooks/cashfree', {
      method: 'POST',
      headers: dropData.headers,
      body: dropData.rawPayload,
    });
    assert.strictEqual(dropRes.status, 200);
    const afterDropStatus = await (
      await fetch(`http://127.0.0.1:58402/api/payments/status/${orderData.attempt_id}`, {
        headers: { 'Authorization': `Bearer ${JWT_USER_A}` },
      })
    ).json();
    assert.strictEqual(
      afterDropStatus.status,
      'pending_customer_action',
      'Closing sheet preserves pending_customer_action'
    );

    // 6b. Simulate PENDING payment on gateway and verify reconcile-status preserves pending state
    await fetch('http://127.0.0.1:58401/mock/simulate-payment', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        order_id: orderData.provider_order_id,
        cf_payment_id: '5114910001',
        payment_status: 'PENDING',
      }),
    });
    const pendingRecon = await (
      await fetch(`http://127.0.0.1:58402/api/payments/reconcile-status/${orderData.attempt_id}`, {
        method: 'POST',
        headers: { 'Authorization': `Bearer ${JWT_USER_A}` },
      })
    ).json();
    assert.strictEqual(pendingRecon.status, 'pending_customer_action');
    assert.strictEqual(pendingRecon.reconciled, false);
    assert.strictEqual(pendingRecon.gateway_status, 'PENDING');
    console.log('PASS: Customer sheet close & PENDING state preserve pending_customer_action without premature failure.');

    // Suite 7: Ingested-but-Unprocessed Webhook Crash Recovery, Late Payment Success & Duplicate Webhook
    console.log('\n--- 7. Ingested-but-Unprocessed Webhook Recovery & Late Payment Success ---');
    // Transition the pending payment to SUCCESS on the gateway (Late Payment Success)
    await fetch('http://127.0.0.1:58401/mock/simulate-payment', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        order_id: orderData.provider_order_id,
        cf_payment_id: '5114910001',
        payment_status: 'SUCCESS',
      }),
    });

    const successWebhook = await (
      await fetch('http://127.0.0.1:58401/mock/generate-webhook', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          order_id: orderData.provider_order_id,
          type: 'PAYMENT_SUCCESS_WEBHOOK',
        }),
      })
    ).json();

    // 7a. Simulate transient gateway outage during first webhook delivery!
    await fetch('http://127.0.0.1:58401/mock/set-gateway-unavailable', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ unavailable: true }),
    });

    const failedDelivery = await fetch('http://127.0.0.1:58402/api/webhooks/cashfree', {
      method: 'POST',
      headers: successWebhook.headers,
      body: successWebhook.rawPayload,
    });
    assert.strictEqual(failedDelivery.status, 502, 'Outage during gateway verification returns 502 for retry');

    // Verify webhook is in DB with processed = false (ingested, NOT processed!)
    const webhookStateMid = sql(
      `select processed, processing_error from orders_private.payment_webhooks where provider = 'cashfree' order by received_at desc limit 1;`
    );
    assert.ok(webhookStateMid.startsWith('f|GATEWAY_HTTP_503'), `Expected unprocessed row, got: ${webhookStateMid}`);

    // Restore gateway availability
    await fetch('http://127.0.0.1:58401/mock/set-gateway-unavailable', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ unavailable: false }),
    });

    // 7b. Retry the EXACT SAME webhook -> must NOT be skipped as ALREADY_PROCESSED!
    const retryDelivery = await fetch('http://127.0.0.1:58402/api/webhooks/cashfree', {
      method: 'POST',
      headers: successWebhook.headers,
      body: successWebhook.rawPayload,
    });
    assert.strictEqual(retryDelivery.status, 200);
    const retryJson = await retryDelivery.json();
    assert.strictEqual(retryJson.status, 'PROCESSED');
    assert.strictEqual(retryJson.processed, true);
    assert.strictEqual(retryJson.recovered_from_unprocessed, true);
    assert.strictEqual(retryJson.reconciliation.status, 'ORDER_CREATED');
    const createdOrderId = retryJson.reconciliation.order_id;

    // Verify webhook row is now processed = true and processing_error is null
    const webhookStateAfter = sql(
      `select processed, coalesce(processing_error, 'NULL') from orders_private.payment_webhooks where provider = 'cashfree' order by received_at desc limit 1;`
    );
    assert.strictEqual(webhookStateAfter, 't|NULL');

    // 7c. Genuine duplicate webhook after completion returns ALREADY_PROCESSED
    const dupDelivery = await fetch('http://127.0.0.1:58402/api/webhooks/cashfree', {
      method: 'POST',
      headers: successWebhook.headers,
      body: successWebhook.rawPayload,
    });
    assert.strictEqual(dupDelivery.status, 200);
    const dupJson = await dupDelivery.json();
    assert.strictEqual(dupJson.status, 'ALREADY_PROCESSED');
    assert.strictEqual(dupJson.processed, true);
    console.log(
      `PASS: Ingested-but-unprocessed webhook recovered, late payment reconciled (${createdOrderId}), and subsequent duplicate skipped.`
    );

    // Suite 8: App Restart Recovery & SDK Callback Duplication
    console.log('\n--- 8. App Restart Recovery & Duplicate SDK Callbacks ---');
    const [cb1, cb2, restartStatus] = await Promise.all([
      fetch(`http://127.0.0.1:58402/api/payments/reconcile-status/${orderData.attempt_id}`, {
        method: 'POST',
        headers: { 'Authorization': `Bearer ${JWT_USER_A}` },
      }),
      fetch(`http://127.0.0.1:58402/api/payments/reconcile-status/${orderData.attempt_id}`, {
        method: 'POST',
        headers: { 'Authorization': `Bearer ${JWT_USER_A}` },
      }),
      fetch(`http://127.0.0.1:58402/api/payments/status/${orderData.attempt_id}`, {
        headers: { 'Authorization': `Bearer ${JWT_USER_A}` },
      }),
    ]);
    const cb1Json = await cb1.json();
    const cb2Json = await cb2.json();
    const restartJson = await restartStatus.json();
    assert.strictEqual(cb1Json.status, 'order_created');
    assert.strictEqual(cb2Json.status, 'order_created');
    assert.strictEqual(restartJson.status, 'order_created');
    assert.strictEqual(restartJson.order_id, createdOrderId);
    assert.ok(restartJson.order_reference.startsWith('MY-'));
    const orderCount = parseInt(sql(`select count(*) from public.orders;`), 10);
    assert.strictEqual(orderCount, 1, 'Exactly 1 order created despite duplicate callbacks & webhooks');
    console.log('PASS: App restart status recovery and duplicate SDK callbacks verified.');

    // Suite 9: Delayed Webhook (> 300s old) & Raw-Body Signature Verification
    console.log('\n--- 9. Delayed Webhook (> 300s) & Raw-Body Signature Verification ---');
    resetFixtures();
    const quoteId2 = issueQuoteForUserA();
    const reqId2 = '11111111-2222-4333-8444-555555555502';
    const order2 = await (
      await fetch('http://127.0.0.1:58402/api/payments/create-order', {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          'Authorization': `Bearer ${JWT_USER_A}`,
        },
        body: JSON.stringify({ quote_id: quoteId2, request_id: reqId2 }),
      })
    ).json();

    const delayedTs = (Date.now() - 600000).toString();
    const delayedWh = await (
      await fetch('http://127.0.0.1:58401/mock/generate-webhook', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ order_id: order2.provider_order_id, timestamp: delayedTs }),
      })
    ).json();

    // Tampered raw body rejected with 401
    const tamperedRes = await fetch('http://127.0.0.1:58402/api/webhooks/cashfree', {
      method: 'POST',
      headers: delayedWh.headers,
      body: delayedWh.rawPayload + ' ',
    });
    assert.strictEqual(tamperedRes.status, 401, 'Single whitespace byte change rejected with 401');

    // Valid delayed webhook verified via gateway and processed
    const delayedOk = await fetch('http://127.0.0.1:58402/api/webhooks/cashfree', {
      method: 'POST',
      headers: delayedWh.headers,
      body: delayedWh.rawPayload,
    });
    assert.strictEqual(delayedOk.status, 200);
    const delayedOkJson = await delayedOk.json();
    assert.strictEqual(delayedOkJson.delayed_recovery_verified, true);
    assert.strictEqual(delayedOkJson.reconciliation.status, 'ORDER_CREATED');
    console.log('PASS: Raw-body byte-level HMAC check and delayed webhook (>10m) recovery verified.');

    // Suite 10: Failed Payment & Immediate Stock Reservation Release
    console.log('\n--- 10. Failed Payment & Immediate Stock Reservation Release ---');
    resetFixtures(1); // Only 1 unit in stock
    const quoteId3 = issueQuoteForUserA();
    const reqId3 = '11111111-2222-4333-8444-555555555503';
    const order3 = await (
      await fetch('http://127.0.0.1:58402/api/payments/create-order', {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          'Authorization': `Bearer ${JWT_USER_A}`,
        },
        body: JSON.stringify({ quote_id: quoteId3, request_id: reqId3 }),
      })
    ).json();

    assert.strictEqual(
      sql(`select orders_private.get_active_reserved_quantity('gate-c-010-offer', null);`),
      '1',
      '1 unit reserved during pending attempt'
    );

    const failWh = await (
      await fetch('http://127.0.0.1:58401/mock/generate-webhook', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          order_id: order3.provider_order_id,
          type: 'PAYMENT_FAILED_WEBHOOK',
          force_new_payment: true,
        }),
      })
    ).json();

    const failWhRes = await fetch('http://127.0.0.1:58402/api/webhooks/cashfree', {
      method: 'POST',
      headers: failWh.headers,
      body: failWh.rawPayload,
    });
    assert.strictEqual(failWhRes.status, 200);
    const failWhJson = await failWhRes.json();
    assert.strictEqual(failWhJson.attempt.status, 'failed');
    assert.strictEqual(
      sql(`select orders_private.get_active_reserved_quantity('gate-c-010-offer', null);`),
      '0',
      'Reservation immediately released upon verified payment failure'
    );
    console.log('PASS: Failed payment verified against gateway, attempt marked failed, stock reservation released.');

    // Suite 11: Incorrect Payment Amount (Mismatch Protection & Auto-Refund)
    console.log('\n--- 11. Incorrect Payment Amount Detection & Automatic Refund Enqueue ---');
    resetFixtures();
    const quoteId4 = issueQuoteForUserA();
    const reqId4 = '11111111-2222-4333-8444-555555555504';
    const order4 = await (
      await fetch('http://127.0.0.1:58402/api/payments/create-order', {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          'Authorization': `Bearer ${JWT_USER_A}`,
        },
        body: JSON.stringify({ quote_id: quoteId4, request_id: reqId4 }),
      })
    ).json();

    // Gateway captures 1400.00 INR instead of authoritative 1600.00 INR (160000 paise)
    const mismatchWh = await (
      await fetch('http://127.0.0.1:58401/mock/generate-webhook', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          order_id: order4.provider_order_id,
          type: 'PAYMENT_SUCCESS_WEBHOOK',
          payment_amount: 1400.0,
          force_new_payment: true,
        }),
      })
    ).json();

    const mismatchRes = await fetch('http://127.0.0.1:58402/api/webhooks/cashfree', {
      method: 'POST',
      headers: mismatchWh.headers,
      body: mismatchWh.rawPayload,
    });
    assert.strictEqual(mismatchRes.status, 200);
    const mismatchJson = await mismatchRes.json();
    assert.strictEqual(mismatchJson.reconciliation.status, 'AMOUNT_MISMATCH_MANUAL_REVIEW');
    assert.strictEqual(mismatchJson.reconciliation.refund_enqueued, true);
    assert.strictEqual(sql(`select count(*) from public.orders;`), '0', 'No order created on amount mismatch');
    console.log('PASS: Incorrect payment amount blocked order creation, flagged manual_review_required, and enqueued refund.');

    // Suite 12: Reservation Expiry, Late Capture Out-of-Stock Compensation & Full Refund Lifecycle
    console.log('\n--- 12. Reservation Expiry, Late Capture Compensation & Refund Execution ---');
    resetFixtures(1); // Only 1 unit in stock
    const quoteId5 = issueQuoteForUserA();
    const reqId5 = '11111111-2222-4333-8444-555555555505';
    const order5 = await (
      await fetch('http://127.0.0.1:58402/api/payments/create-order', {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          'Authorization': `Bearer ${JWT_USER_A}`,
        },
        body: JSON.stringify({ quote_id: quoteId5, request_id: reqId5 }),
      })
    ).json();

    // Fast-forward reservation expiry in DB and trigger expire-reservations endpoint
    sql(
      `update public.payment_attempts set reserved_until = clock_timestamp() - interval '1 minute' where id = '${order5.attempt_id}'::uuid;
       update orders_private.stock_reservations set expires_at = clock_timestamp() - interval '1 minute' where attempt_id = '${order5.attempt_id}'::uuid;`
    );
    const expRes = await (
      await fetch('http://127.0.0.1:58402/api/payments/expire-reservations', { method: 'POST' })
    ).json();
    assert.strictEqual(expRes.released_count, 1);

    const expiredAttempt = await (
      await fetch(`http://127.0.0.1:58402/api/payments/status/${order5.attempt_id}`, {
        headers: { 'Authorization': `Bearer ${JWT_USER_A}` },
      })
    ).json();
    assert.strictEqual(expiredAttempt.status, 'expired');

    // Another customer buys the last unit of stock after expiry
    sql(`update public.product_offers set stock_quantity = 0, in_stock = false where id = 'gate-c-010-offer';`);

    // Now a late UPI capture arrives for order5!
    const lateWh = await (
      await fetch('http://127.0.0.1:58401/mock/generate-webhook', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          order_id: order5.provider_order_id,
          type: 'PAYMENT_SUCCESS_WEBHOOK',
          force_new_payment: true,
        }),
      })
    ).json();

    const lateWhRes = await fetch('http://127.0.0.1:58402/api/webhooks/cashfree', {
      method: 'POST',
      headers: lateWh.headers,
      body: lateWh.rawPayload,
    });
    assert.strictEqual(lateWhRes.status, 200);
    const lateWhJson = await lateWhRes.json();
    assert.strictEqual(lateWhJson.reconciliation.status, 'REFUND_ENQUEUED_OUT_OF_STOCK');

    // Execute the queued refund via POST /api/payments/refunds/:attempt_id
    const execRefRes = await fetch(`http://127.0.0.1:58402/api/payments/refunds/${order5.attempt_id}`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'Authorization': `Bearer ${JWT_USER_A}`,
      },
      body: JSON.stringify({}),
    });
    assert.strictEqual(execRefRes.status, 200);
    const execRefJson = await execRefRes.json();
    assert.strictEqual(execRefJson.status, 'processed');
    assert.strictEqual(execRefJson.attempt_status, 'refunded');
    assert.ok(execRefJson.provider_refund_id);

    // Verify customer refund list & cross-account isolation on refunds
    const refundsA = await (
      await fetch('http://127.0.0.1:58402/api/payments/refunds', {
        headers: { 'Authorization': `Bearer ${JWT_USER_A}` },
      })
    ).json();
    assert.strictEqual(refundsA.refunds.length, 1);
    assert.strictEqual(refundsA.refunds[0].status, 'processed');
    assert.strictEqual(refundsA.refunds[0].reason, 'INVENTORY_UNAVAILABLE_AFTER_PAYMENT');

    const refundsB = await (
      await fetch('http://127.0.0.1:58402/api/payments/refunds', {
        headers: { 'Authorization': `Bearer ${JWT_USER_B}` },
      })
    ).json();
    assert.strictEqual(refundsB.refunds.length, 0, 'User B cannot see User A refunds');
    console.log('PASS: Reservation expiry, late-capture compensation, and full gateway refund lifecycle verified.');

    // Suite 13: Maintenance Cron Secret Guard & RS256 Key-Rotation Server Integration
    console.log('\n--- 13. Maintenance Cron Secret Guard & RS256 Server Integration ---');
    const cronTestServer = new MyoonPaymentServer({
      port: 58403,
      cashfreeGatewayUrl: 'http://127.0.0.1:58401',
      containerName: CONTAINER,
      cronSecret: 'secret-cron-token-xyz',
      jwtAlgorithm: 'RS256',
      jwtKeys: keysMap,
    });
    await cronTestServer.start();
    try {
      // 13a. Expire reservations endpoint without secret -> 401
      const noSecRes = await fetch('http://127.0.0.1:58403/api/payments/expire-reservations', {
        method: 'POST',
      });
      assert.strictEqual(noSecRes.status, 401, 'Request without cron secret must return 401');

      // 13b. Expire reservations endpoint with invalid secret -> 401
      const badSecRes = await fetch('http://127.0.0.1:58403/api/payments/expire-reservations', {
        method: 'POST',
        headers: { 'x-cron-secret': 'wrong-token' },
      });
      assert.strictEqual(badSecRes.status, 401, 'Request with wrong cron secret must return 401');

      // 13c. Expire reservations endpoint with valid x-cron-secret -> 200
      const okSecRes1 = await fetch('http://127.0.0.1:58403/api/payments/expire-reservations', {
        method: 'POST',
        headers: { 'x-cron-secret': 'secret-cron-token-xyz' },
      });
      assert.strictEqual(okSecRes1.status, 200);

      // 13d. Expire reservations endpoint with valid Bearer cron secret -> 200
      const okSecRes2 = await fetch('http://127.0.0.1:58403/api/payments/expire-reservations', {
        method: 'POST',
        headers: { 'Authorization': 'Bearer secret-cron-token-xyz' },
      });
      assert.strictEqual(okSecRes2.status, 200);

      // 13e. RS256 Token authentication on server with key rotation
      const rsaAuthRes = await fetch('http://127.0.0.1:58403/api/payments/refunds', {
        method: 'GET',
        headers: { 'Authorization': `Bearer ${rsaJwt1}` },
      });
      assert.strictEqual(rsaAuthRes.status, 200, 'Server with RS256 key rotation accepts valid RS256 token');

      // 13f. HS256 Token on RS256-configured server is rejected (algorithm confusion defense)
      const hsAuthRes = await fetch('http://127.0.0.1:58403/api/payments/refunds', {
        method: 'GET',
        headers: { 'Authorization': `Bearer ${JWT_USER_A}` },
      });
      assert.strictEqual(hsAuthRes.status, 401, 'Server with RS256 rejects HS256 token');
      console.log('PASS: Maintenance cron secret protection and RS256 key-rotation server integration verified.');
    } finally {
      await cronTestServer.stop();
    }

    console.log('\n========================================================================');
    console.log('ALL P4B4A CASHFREE SANDBOX ACCEPTANCE & RECOVERY SUITES PASSED (13/13)!');
    console.log('========================================================================');
  } finally {
    await myoonServer.stop();
    await cfMock.stop();
  }
}

run().catch((err) => {
  console.error('\nFAILURE:', err);
  process.exit(1);
});
