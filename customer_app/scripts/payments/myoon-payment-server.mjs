// LOCAL TEST TOOLING ONLY. Trusted MYOON Payment Backend Server.
// Implements server-authoritative Cashfree sandbox order creation, session management,
// Supabase Auth JWT verification, active gateway status verification,
// crash-resilient idempotent webhook processing, and refund lifecycle recovery.
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { timingSafeEqual, createHmac, createSign, createVerify } from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { MOCK_CLIENT_ID, MOCK_CLIENT_SECRET, SUPPORTED_API_VERSIONS } from './cashfree-mock-server.mjs';

export const MOCK_JWT_SECRET = 'myoon-local-super-secret-jwt-signing-key-32-chars!';
export const CASHFREE_SANDBOX_BASE_URL = 'https://sandbox.cashfree.com';

export function assertSandboxOnly(gatewayUrl, clientId, clientSecret) {
  const normalizedUrl = String(gatewayUrl || '').toLowerCase();
  if (normalizedUrl.includes('api.cashfree.com') && !normalizedUrl.includes('sandbox')) {
    throw new Error('SECURITY VIOLATION: Production Cashfree URL (api.cashfree.com) is strictly prohibited.');
  }
  if (String(clientSecret || '').startsWith('cfsk_ma_prod_') || String(clientId || '').startsWith('PROD')) {
    throw new Error('SECURITY VIOLATION: Production Cashfree credentials are strictly prohibited.');
  }
}

export function paiseToRupeesDecimal(paise) {
  if (typeof paise !== 'number' && typeof paise !== 'bigint') {
    throw new TypeError(`Expected integer paise, got ${typeof paise}`);
  }
  const p = BigInt(paise);
  if (p <= 0n) {
    throw new RangeError(`Amount in paise must be positive, got ${p}`);
  }
  const whole = p / 100n;
  const rem = p % 100n;
  return `${whole}.${rem.toString().padStart(2, '0')}`;
}

export function rupeesDecimalToPaise(val) {
  const s = String(val).trim();
  const match = s.match(/^(\d+)(?:\.(\d{1,2}))?$/);
  if (!match) throw new Error(`Invalid rupee decimal string: "${val}"`);
  const whole = BigInt(match[1]);
  const decimals = match[2] ? match[2].padEnd(2, '0') : '00';
  return whole * 100n + BigInt(decimals);
}

export function extractJson(stdout) {
  const lines = stdout.split('\n').map((l) => l.trim()).filter(Boolean);
  for (let i = lines.length - 1; i >= 0; i--) {
    const line = lines[i];
    if ((line.startsWith('{') && line.endsWith('}')) || (line.startsWith('[') && line.endsWith(']'))) {
      return JSON.parse(line);
    }
  }
  throw new Error(`No JSON found in psql output:\n${stdout}`);
}

function base64UrlEncode(str) {
  return Buffer.from(str)
    .toString('base64')
    .replace(/=/g, '')
    .replace(/\+/g, '-')
    .replace(/\//g, '_');
}

function base64UrlDecode(str) {
  let b64 = str.replace(/-/g, '+').replace(/_/g, '/');
  while (b64.length % 4) b64 += '=';
  return Buffer.from(b64, 'base64').toString('utf8');
}

export function signTestJwt(claims, secretOrPrivateKey = MOCK_JWT_SECRET, expSeconds = 3600, opts = {}) {
  const now = Math.floor(Date.now() / 1000);
  const payload = {
    aud: 'authenticated',
    role: 'authenticated',
    iat: now,
    exp: now + expSeconds,
    ...(opts.issuer ? { iss: opts.issuer } : {}),
    ...claims,
  };
  const alg = opts.algorithm || 'HS256';
  const header = {
    alg,
    typ: 'JWT',
    ...(opts.kid ? { kid: opts.kid } : {}),
  };
  const hEnc = base64UrlEncode(JSON.stringify(header));
  const pEnc = base64UrlEncode(JSON.stringify(payload));

  if (alg === 'HS256') {
    const sig = createHmac('sha256', secretOrPrivateKey)
      .update(`${hEnc}.${pEnc}`)
      .digest('base64')
      .replace(/=/g, '')
      .replace(/\+/g, '-')
      .replace(/\//g, '_');
    return `${hEnc}.${pEnc}.${sig}`;
  } else if (alg === 'RS256') {
    const signer = createSign('RSA-SHA256');
    signer.update(`${hEnc}.${pEnc}`);
    const sig = signer.sign(secretOrPrivateKey, 'base64')
      .replace(/=/g, '')
      .replace(/\+/g, '-')
      .replace(/\//g, '_');
    return `${hEnc}.${pEnc}.${sig}`;
  }
  throw new Error(`Unsupported JWT signing algorithm: ${alg}`);
}

const UUID_REGEX = /^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$/;

export function verifyJwt(token, secretOrKeys = MOCK_JWT_SECRET, opts = {}) {
  if (!token || typeof token !== 'string') return null;
  const parts = token.split('.');
  if (parts.length !== 3) return null;
  const [hEnc, pEnc, sig] = parts;

  let header;
  try {
    header = JSON.parse(base64UrlDecode(hEnc));
  } catch {
    return null;
  }
  if (!header || typeof header !== 'object') {
    return null;
  }

  const expectedAlg = opts.algorithm || 'HS256';
  if (header.alg !== expectedAlg || (header.typ && header.typ !== 'JWT')) {
    return null; // Reject mismatched algorithm or non-JWT typ
  }

  // Key resolution: support single secret/key or kid rotation map
  let keyToUse = secretOrKeys;
  if (secretOrKeys && typeof secretOrKeys === 'object' && !(secretOrKeys instanceof Buffer)) {
    if (header.kid) {
      keyToUse = secretOrKeys[header.kid];
      if (!keyToUse) return null; // Unknown kid -> fail closed
    } else if (secretOrKeys.default) {
      keyToUse = secretOrKeys.default;
    } else {
      return null;
    }
  }

  if (!keyToUse) return null;

  if (expectedAlg === 'HS256') {
    const expectedSig = createHmac('sha256', keyToUse)
      .update(`${hEnc}.${pEnc}`)
      .digest('base64')
      .replace(/=/g, '')
      .replace(/\+/g, '-')
      .replace(/\//g, '_');

    const expBuf = Buffer.from(expectedSig);
    const provBuf = Buffer.from(sig);
    if (expBuf.length !== provBuf.length || !timingSafeEqual(expBuf, provBuf)) {
      return null;
    }
  } else if (expectedAlg === 'RS256') {
    try {
      const verifier = createVerify('RSA-SHA256');
      verifier.update(`${hEnc}.${pEnc}`);
      const rawSig = Buffer.from(sig.replace(/-/g, '+').replace(/_/g, '/'), 'base64');
      const valid = verifier.verify(keyToUse, rawSig);
      if (!valid) return null;
    } catch {
      return null;
    }
  } else {
    return null; // Unsupported algorithm -> fail closed
  }

  try {
    const payload = JSON.parse(base64UrlDecode(pEnc));
    if (!payload || typeof payload !== 'object') return null;
    if (!payload.sub || !UUID_REGEX.test(payload.sub)) return null;
    if (payload.aud !== 'authenticated') return null;
    if (payload.role !== 'authenticated') return null;
    if (typeof payload.exp !== 'number') return null;

    if (opts.issuer && payload.iss !== opts.issuer) {
      return null; // Issuer mismatch -> fail closed
    }

    const now = Math.floor(Date.now() / 1000);
    if (payload.exp <= now) {
      return null; // Expired
    }
    if (payload.nbf !== undefined && (typeof payload.nbf !== 'number' || payload.nbf > now)) {
      return null; // Not yet valid
    }
    return payload;
  } catch {
    return null;
  }
}

export class MyoonPaymentServer {
  constructor(opts = {}) {
    this.port = opts.port || 58402;
    this.cashfreeGatewayUrl =
      opts.cashfreeGatewayUrl ||
      process.env.CASHFREE_BASE_URL ||
      'http://127.0.0.1:58401';
    this.jwtSecret = opts.jwtSecret || process.env.SUPABASE_JWT_SECRET || MOCK_JWT_SECRET;
    this.clientId =
      opts.clientId ||
      process.env.CASHFREE_APP_ID ||
      process.env.CASHFREE_CLIENT_ID ||
      MOCK_CLIENT_ID;
    this.clientSecret =
      opts.clientSecret ||
      process.env.CASHFREE_SECRET_KEY ||
      process.env.CASHFREE_CLIENT_SECRET ||
      MOCK_CLIENT_SECRET;
    this.apiVersion = opts.apiVersion || process.env.CASHFREE_API_VERSION || '2025-01-01';
    this.authVerifyUrl = opts.authVerifyUrl || process.env.SUPABASE_AUTH_VERIFY_URL || null;
    this.jwtAlgorithm = opts.jwtAlgorithm || process.env.SUPABASE_JWT_ALGORITHM || 'HS256';
    this.jwtIssuer = opts.jwtIssuer || process.env.SUPABASE_JWT_ISSUER || null;
    this.jwtKeys = opts.jwtKeys || null;
    this.cronSecret = opts.cronSecret || process.env.CRON_SECRET || null;

    if (!SUPPORTED_API_VERSIONS.includes(this.apiVersion)) {
      throw new Error(`Unsupported Cashfree API version: ${this.apiVersion}`);
    }
    assertSandboxOnly(this.cashfreeGatewayUrl, this.clientId, this.clientSecret);

    if (opts.containerName) {
      this.containerName = opts.containerName;
    } else {
      const containerFile = path.resolve('artifacts/online_payments/container.txt');
      if (fs.existsSync(containerFile)) {
        this.containerName = fs.readFileSync(containerFile, 'utf8').trim();
      } else {
        this.containerName = 'myoon-payments-20261110220330';
      }
    }
    this.server = null;
  }

  start() {
    return new Promise((resolve, reject) => {
      this.server = http.createServer((req, res) => this._handle(req, res));
      this.server.on('error', reject);
      this.server.listen(this.port, '127.0.0.1', () => resolve(this.port));
    });
  }

  stop() {
    return new Promise((resolve) => {
      if (this.server) {
        this.server.close(() => resolve());
      } else {
        resolve();
      }
    });
  }

  _json(res, statusCode, body) {
    const data = Buffer.from(JSON.stringify(body));
    res.writeHead(statusCode, {
      'Content-Type': 'application/json',
      'Content-Length': data.length,
    });
    res.end(data);
  }

  async _readRaw(req) {
    const chunks = [];
    for await (const chunk of req) chunks.push(chunk);
    const buf = Buffer.concat(chunks);
    const text = buf.toString('utf8');
    let parsed = null;
    try {
      parsed = text ? JSON.parse(text) : {};
    } catch {}
    return { buffer: buf, text, parsed };
  }

  async _authenticate(req) {
    const authHeader = req.headers['authorization'];
    if (!authHeader || !authHeader.startsWith('Bearer ')) {
      return null;
    }
    const token = authHeader.slice(7).trim();
    const claims = verifyJwt(token, this.jwtKeys || this.jwtSecret, {
      algorithm: this.jwtAlgorithm,
      issuer: this.jwtIssuer,
    });
    if (!claims) {
      return null;
    }
    if (this.authVerifyUrl) {
      try {
        const verifyRes = await fetch(this.authVerifyUrl, {
          headers: { Authorization: `Bearer ${token}` },
        });
        if (!verifyRes.ok) return null;
        const userObj = await verifyRes.json();
        if (!userObj || userObj.id !== claims.sub) return null;
      } catch {
        return null;
      }
    }
    return claims;
  }

  _sql(query, asUser = null) {
    let sqlCmd = query;
    if (asUser) {
      if (!UUID_REGEX.test(asUser)) {
        throw new Error('Invalid user UUID for SQL context');
      }
      const claimsJson = JSON.stringify({
        sub: asUser,
        role: 'authenticated',
        aud: 'authenticated',
      }).replace(/'/g, "''");
      sqlCmd = [
        'begin;',
        'set local role authenticated;',
        `select set_config('request.jwt.claim.sub', '${asUser}', true);`,
        `select set_config('request.jwt.claim.role', 'authenticated', true);`,
        `select set_config('request.jwt.claims', '${claimsJson}', true);`,
        query,
        'commit;',
      ].join(' ');
    }
    const r = spawnSync(
      'docker',
      [
        '--context',
        'desktop-linux',
        'exec',
        '-i',
        this.containerName,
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
    if (r.status !== 0) {
      const err = (r.stderr || r.stdout || 'psql error').trim();
      throw new Error(`DB Error: ${err}`);
    }
    return r.stdout.trim();
  }

  _cfHeaders(extra = {}) {
    return {
      'x-client-id': this.clientId,
      'x-client-secret': this.clientSecret,
      'x-api-version': this.apiVersion,
      'Content-Type': 'application/json',
      ...extra,
    };
  }

  _mapInstrument(group) {
    const g = String(group || 'upi').toLowerCase();
    if (g.includes('card')) return 'card';
    if (g.includes('net') || g.includes('bank')) return 'netbanking';
    if (g.includes('wallet')) return 'wallet';
    return 'upi';
  }

  _recordFailedPaymentInDb(providerOrderId, cfPaymentId, failureReason, detailsObj, webhookEventId = null) {
    const safeOrder = providerOrderId.replace(/'/g, "''");
    const safePayId = String(cfPaymentId || '').replace(/'/g, "''");
    const safeReason = String(failureReason || 'PAYMENT_FAILED').replace(/'/g, "''");
    const safeDetails = JSON.stringify(detailsObj || {}).replace(/'/g, "''");
    const webhookUpdate = webhookEventId
      ? `update orders_private.payment_webhooks set processed = true, processed_at = clock_timestamp(), processing_error = null where provider = 'cashfree' and event_id = '${webhookEventId.replace(/'/g, "''")}';`
      : '';

    const sqlQuery = `
      begin;
      do $$
      declare
        v_att public.payment_attempts%rowtype;
      begin
        select * into v_att from public.payment_attempts
        where provider = 'cashfree' and provider_order_id = '${safeOrder}'
        for update;

        if found and v_att.status in ('initiated', 'awaiting_provider_order', 'pending_customer_action') then
          update public.payment_attempts
          set status = 'failed',
              provider_payment_id = nullif('${safePayId}', ''),
              failure_reason = '${safeReason}',
              instrument_details = coalesce(instrument_details, '{}'::jsonb) || '${safeDetails}'::jsonb,
              updated_at = clock_timestamp()
          where id = v_att.id;

          update orders_private.stock_reservations
          set released = true
          where attempt_id = v_att.id and not committed and not released;

          insert into orders_private.payment_audit_events (
            attempt_id, from_status, to_status, actor_type, notes, event_data
          ) values (
            v_att.id, v_att.status, 'failed', 'webhook',
            'Payment failed at gateway: ${safeReason}',
            '${safeDetails}'::jsonb
          );
        end if;
      end $$;
      ${webhookUpdate}
      select jsonb_build_object(
        'attempt_id', id,
        'status', status,
        'failure_reason', failure_reason
      ) from public.payment_attempts where provider = 'cashfree' and provider_order_id = '${safeOrder}';
      commit;
    `;
    const out = this._sql(sqlQuery);
    return extractJson(out);
  }

  async _handle(req, res) {
    const url = new URL(req.url, `http://${req.headers.host || '127.0.0.1'}`);
    const method = req.method;

    // 1. POST /api/payments/create-order
    if (method === 'POST' && url.pathname === '/api/payments/create-order') {
      const auth = await this._authenticate(req);
      if (!auth) {
        return this._json(res, 401, { error: 'Valid authenticated Supabase customer JWT required' });
      }
      const userId = auth.sub;

      const { parsed } = await this._readRaw(req);
      if (!parsed || !UUID_REGEX.test(parsed.quote_id || '') || !UUID_REGEX.test(parsed.request_id || '')) {
        return this._json(res, 400, { error: 'Valid quote_id and request_id UUIDs required' });
      }
      // Reject any caller attempt to supply or override payment amount
      if (parsed.amount !== undefined || parsed.amount_paise !== undefined || parsed.order_amount !== undefined) {
        return this._json(res, 400, { error: 'Client-supplied payment amounts are prohibited' });
      }

      try {
        // Step 1: Create local attempt in DB (Enforces quote validation, stock reservation, 12m TTL)
        const createSql = `select public.payment_attempt_create('${parsed.quote_id}'::uuid, '${parsed.request_id}'::uuid, 'cashfree');`;
        const createOut = this._sql(createSql, userId);
        const attempt = extractJson(createOut);

        const attemptId = attempt.attempt_id;
        const amountPaise = BigInt(attempt.amount_paise);
        const isReplay = attempt.idempotent_replay === true;

        // If idempotent replay and provider order already attached, return immediately
        if (isReplay && attempt.provider_order_id) {
          const getSql = `select public.payment_attempt_get('${attemptId}'::uuid);`;
          const getOut = this._sql(getSql, userId);
          const fullAttempt = extractJson(getOut);
          return this._json(res, 200, {
            attempt_id: attemptId,
            provider_order_id: fullAttempt.provider_order_id,
            payment_session_id: fullAttempt.payment_session_id,
            amount_paise: amountPaise.toString(),
            currency: fullAttempt.currency,
            reserved_until: fullAttempt.reserved_until,
            idempotent_replay: true,
            status: fullAttempt.status,
          });
        }

        // Step 2: Convert integer paise to decimal rupees avoiding float roundoff
        const orderAmountDecimal = paiseToRupeesDecimal(amountPaise);
        const providerOrderId = `cf_ord_${attemptId.replace(/-/g, '').slice(0, 20)}`;

        // Step 3: Call Cashfree Sandbox PG Order API using server-only credentials
        const cfReqPayload = JSON.stringify({
          order_id: providerOrderId,
          order_amount: Number(orderAmountDecimal),
          order_currency: 'INR',
          customer_details: {
            customer_id: userId,
            customer_email: `user_${userId.slice(0, 8)}@myoon.in`,
            customer_phone: '9999999999',
          },
          order_expiry_time: attempt.reserved_until,
          order_meta: {
            notify_url: `https://webhooks.myoon.internal/api/webhooks/cashfree`,
          },
        });

        const cfRes = await fetch(`${this.cashfreeGatewayUrl}/pg/orders`, {
          method: 'POST',
          headers: this._cfHeaders({
            'x-idempotency-key': parsed.request_id,
          }),
          body: cfReqPayload,
        });

        if (!cfRes.ok) {
          const cfErr = await cfRes.json().catch(() => ({}));
          return this._json(res, 502, { error: 'Cashfree order creation failed', details: cfErr });
        }

        const cfOrder = await cfRes.json();
        const paymentSessionId = cfOrder.payment_session_id;
        const cfOrderId = String(cfOrder.cf_order_id || '');

        // Step 4: Attach provider order ID and payment session ID in DB
        const metaJson = JSON.stringify({
          sdk: 'flutter_cashfree_pg_sdk',
          cf_stage: 'SANDBOX',
          cf_api_version: this.apiVersion,
          cf_order_id: cfOrderId,
        }).replace(/'/g, "''");

        const attachSql = `select orders_private.payment_attempt_attach_provider('${attemptId}'::uuid, '${providerOrderId}', '${paymentSessionId}', '${metaJson}'::jsonb);`;
        const attachOut = this._sql(attachSql);
        const attached = extractJson(attachOut);

        return this._json(res, 200, {
          attempt_id: attemptId,
          provider_order_id: providerOrderId,
          payment_session_id: paymentSessionId,
          amount_paise: amountPaise.toString(),
          currency: 'INR',
          reserved_until: attached.reserved_until,
          status: 'pending_customer_action',
          idempotent_replay: isReplay,
        });
      } catch (err) {
        if (err.message.includes('42501') || err.message.includes('another user') || err.message.includes('Quote unavailable')) {
          return this._json(res, 403, { error: 'Forbidden: quote or request does not belong to customer' });
        }
        if (err.message.includes('22023')) {
          return this._json(res, 409, { error: err.message });
        }
        return this._json(res, 500, { error: err.message });
      }
    }

    // 2. GET /api/payments/status/:attempt_id
    const statusMatch = url.pathname.match(/^\/api\/payments\/status\/([0-9a-fA-F-]+)$/);
    if (method === 'GET' && statusMatch) {
      const auth = await this._authenticate(req);
      if (!auth) {
        return this._json(res, 401, { error: 'Authentication required' });
      }
      const userId = auth.sub;
      const attemptId = statusMatch[1];
      if (!UUID_REGEX.test(attemptId)) {
        return this._json(res, 400, { error: 'Invalid attempt UUID' });
      }
      try {
        const getSql = `select public.payment_attempt_get('${attemptId}'::uuid);`;
        const out = this._sql(getSql, userId);
        const data = extractJson(out);
        if (!data || Object.keys(data).length === 0) {
          return this._json(res, 404, { error: 'Payment attempt not found or access denied' });
        }
        return this._json(res, 200, data);
      } catch (err) {
        if (err.message.includes('not found') || err.message.includes('P0002') || err.message.includes('42501') || err.message.includes('22023')) {
          return this._json(res, 404, { error: 'Payment attempt not found or access denied' });
        }
        return this._json(res, 500, { error: err.message });
      }
    }

    // 3. POST /api/payments/reconcile-status/:attempt_id
    // Active server-side reconciliation when SDK client callback fires, sheet closes, or app restarts
    const reconMatch = url.pathname.match(/^\/api\/payments\/reconcile-status\/([0-9a-fA-F-]+)$/);
    if (method === 'POST' && reconMatch) {
      const auth = await this._authenticate(req);
      if (!auth) {
        return this._json(res, 401, { error: 'Authentication required' });
      }
      const userId = auth.sub;
      const attemptId = reconMatch[1];
      if (!UUID_REGEX.test(attemptId)) {
        return this._json(res, 400, { error: 'Invalid attempt UUID' });
      }

      try {
        const getSql = `select public.payment_attempt_get('${attemptId}'::uuid);`;
        const out = this._sql(getSql, userId);
        const attemptData = extractJson(out);
        if (!attemptData || !attemptData.attempt_id) {
          return this._json(res, 404, { error: 'Payment attempt not found or access denied' });
        }

        // Terminal states return immediately
        const terminalStates = [
          'order_created',
          'failed',
          'expired',
          'reconciliation_failed',
          'manual_review_required',
          'refund_required',
          'refund_processing',
          'refunded',
        ];
        if (terminalStates.includes(attemptData.status)) {
          return this._json(res, 200, {
            status: attemptData.status,
            reconciled: attemptData.status === 'order_created',
            attempt: attemptData,
          });
        }

        const providerOrderId = attemptData.provider_order_id;
        if (!providerOrderId) {
          return this._json(res, 200, {
            status: attemptData.status,
            reconciled: false,
            attempt: attemptData,
          });
        }

        // Active server-to-server polling to Cashfree Gateway
        const cfRes = await fetch(`${this.cashfreeGatewayUrl}/pg/orders/${providerOrderId}/payments`, {
          method: 'GET',
          headers: this._cfHeaders(),
        });

        if (!cfRes.ok) {
          return this._json(res, 502, { error: 'Failed to query gateway for payments' });
        }

        const payments = await cfRes.json();
        const paymentList = Array.isArray(payments) ? payments : [];
        const successfulPayment = paymentList.find((p) => p.payment_status === 'SUCCESS');

        if (successfulPayment) {
          const cfPaymentId = String(successfulPayment.cf_payment_id);
          const rawAmount = successfulPayment.payment_amount;
          const amountPaise = rupeesDecimalToPaise(rawAmount);
          const mappedMethod = this._mapInstrument(successfulPayment.payment_group);

          const escapedPayload = JSON.stringify(successfulPayment).replace(/'/g, "''");
          const reconSql = `select orders_private.reconcile_captured_payment('cashfree', '${providerOrderId}', '${cfPaymentId}', ${amountPaise}, '${mappedMethod}', '${escapedPayload}'::jsonb);`;
          const reconOut = this._sql(reconSql);
          const reconRes = extractJson(reconOut);

          const refreshedAttempt = extractJson(this._sql(getSql, userId));
          return this._json(res, 200, {
            status: refreshedAttempt.status,
            reconciled: refreshedAttempt.status === 'order_created',
            reconciliation: reconRes,
            attempt: refreshedAttempt,
          });
        }

        // Check if gateway explicitly reports FAILED (and no PENDING payment exists)
        const pendingPayment = paymentList.find((p) => p.payment_status === 'PENDING');
        const failedPayment = paymentList.find((p) => p.payment_status === 'FAILED');

        if (failedPayment && !pendingPayment) {
          const reason =
            failedPayment.error_details?.error_description ||
            failedPayment.payment_message ||
            'PAYMENT_FAILED';
          this._recordFailedPaymentInDb(providerOrderId, failedPayment.cf_payment_id, reason, failedPayment);
          const refreshedAttempt = extractJson(this._sql(getSql, userId));
          return this._json(res, 200, {
            status: refreshedAttempt.status,
            reconciled: false,
            gateway_status: 'FAILED',
            attempt: refreshedAttempt,
          });
        }

        // Otherwise (PENDING, USER_DROPPED, or no payment submitted yet): preserve pending_customer_action
        const latestStatus = paymentList.length > 0 ? paymentList[paymentList.length - 1].payment_status : 'NOT_ATTEMPTED';
        return this._json(res, 200, {
          status: attemptData.status,
          reconciled: false,
          gateway_status: latestStatus,
          attempt: attemptData,
        });
      } catch (err) {
        if (err.message.includes('not found') || err.message.includes('22023') || err.message.includes('42501')) {
          return this._json(res, 404, { error: 'Payment attempt not found or access denied' });
        }
        return this._json(res, 500, { error: err.message });
      }
    }

    // 4. POST /api/payments/expire-reservations
    if (method === 'POST' && url.pathname === '/api/payments/expire-reservations') {
      const isLoopback =
        req.socket.remoteAddress === '127.0.0.1' ||
        req.socket.remoteAddress === '::1' ||
        req.socket.remoteAddress === '::ffff:127.0.0.1';
      const authHdr = req.headers['authorization'];
      const cronHdr = req.headers['x-cron-secret'];
      const bearerToken = authHdr && authHdr.startsWith('Bearer ') ? authHdr.slice(7).trim() : null;
      const providedSecret = cronHdr || bearerToken;

      if (this.cronSecret) {
        if (!providedSecret || providedSecret !== this.cronSecret) {
          return this._json(res, 401, { error: 'Invalid or missing cron secret' });
        }
      } else if (!isLoopback) {
        return this._json(res, 403, { error: 'External invocation forbidden without configured CRON_SECRET' });
      }

      try {
        const out = this._sql(`select orders_private.release_expired_reservations();`);
        const releasedCount = parseInt(out.trim(), 10) || 0;
        return this._json(res, 200, { released_count: releasedCount });
      } catch (err) {
        return this._json(res, 500, { error: err.message });
      }
    }

    // 5. GET /api/payments/refunds (Account-scoped customer refund list)
    if (method === 'GET' && url.pathname === '/api/payments/refunds') {
      const auth = await this._authenticate(req);
      if (!auth) {
        return this._json(res, 401, { error: 'Authentication required' });
      }
      try {
        const out = this._sql(`select public.payment_refunds_list();`, auth.sub);
        return this._json(res, 200, extractJson(out));
      } catch (err) {
        return this._json(res, 500, { error: err.message });
      }
    }

    // 6. POST /api/payments/refunds/:attempt_id (Execute & sync pending refund with Cashfree Sandbox)
    const refundExecMatch = url.pathname.match(/^\/api\/payments\/refunds\/([0-9a-fA-F-]+)$/);
    if (method === 'POST' && refundExecMatch) {
      const auth = await this._authenticate(req);
      if (!auth) {
        return this._json(res, 401, { error: 'Authentication required' });
      }
      const userId = auth.sub;
      const attemptId = refundExecMatch[1];
      if (!UUID_REGEX.test(attemptId)) {
        return this._json(res, 400, { error: 'Invalid attempt UUID' });
      }

      const { parsed } = await this._readRaw(req);

      try {
        // Verify ownership first via customer-scoped RPC
        const getSql = `select public.payment_attempt_get('${attemptId}'::uuid);`;
        const attemptData = extractJson(this._sql(getSql, userId));
        if (!attemptData || !attemptData.attempt_id) {
          return this._json(res, 404, { error: 'Payment attempt not found or access denied' });
        }

        // Fetch pending or processing refund row for this attempt
        const findRefundSql = `
          select coalesce(
            (select row_to_json(pr)::text from public.payment_refunds pr
             where pr.payment_attempt_id = '${attemptId}'::uuid and pr.user_id = '${userId}'::uuid
             order by pr.created_at desc limit 1),
            '{}'
          );
        `;
        const refundRow = extractJson(this._sql(findRefundSql));
        if (!refundRow || !refundRow.id) {
          return this._json(res, 404, { error: 'No eligible refund queued for this payment attempt' });
        }

        if (refundRow.status === 'processed') {
          return this._json(res, 200, {
            status: 'processed',
            refund_id: refundRow.id,
            provider_refund_id: refundRow.provider_refund_id,
            amount_paise: refundRow.amount_paise,
            idempotent_replay: true,
          });
        }

        const providerOrderId = attemptData.provider_order_id;
        const refundAmountDecimal = paiseToRupeesDecimal(BigInt(refundRow.amount_paise));
        const merchantRefundId = `myoon_ref_${refundRow.id.replace(/-/g, '').slice(0, 20)}`;

        const cfRefundRes = await fetch(`${this.cashfreeGatewayUrl}/pg/orders/${providerOrderId}/refunds`, {
          method: 'POST',
          headers: this._cfHeaders({
            'x-idempotency-key': refundRow.id,
          }),
          body: JSON.stringify({
            refund_id: merchantRefundId,
            refund_amount: Number(refundAmountDecimal),
            refund_note: refundRow.reason,
            refund_speed: 'STANDARD',
            simulate_pending: Boolean(parsed?.simulate_pending),
          }),
        });

        if (!cfRefundRes.ok) {
          const cfErr = await cfRefundRes.json().catch(() => ({}));
          return this._json(res, 502, { error: 'Cashfree refund submission failed', details: cfErr });
        }

        const cfRefund = await cfRefundRes.json();
        const isProcessed = cfRefund.refund_status === 'SUCCESS';
        const newRefundStatus = isProcessed ? 'processed' : 'processing';
        const newAttemptStatus = isProcessed ? 'refunded' : 'refund_processing';
        const newOrderPaymentStatus = isProcessed ? 'refunded' : 'refund_pending';
        const escapedResp = JSON.stringify(cfRefund).replace(/'/g, "''");

        const updateRefundSql = `
          begin;
          update public.payment_refunds
          set provider_refund_id = '${String(cfRefund.cf_refund_id).replace(/'/g, "''")}',
              status = '${newRefundStatus}',
              gateway_response = '${escapedResp}'::jsonb,
              updated_at = clock_timestamp()
          where id = '${refundRow.id}'::uuid;

          update public.payment_attempts
          set status = '${newAttemptStatus}',
              updated_at = clock_timestamp()
          where id = '${attemptId}'::uuid;

          update public.order_payments
          set payment_status = '${newOrderPaymentStatus}'
          where payment_attempt_id = '${attemptId}'::uuid;

          insert into orders_private.payment_audit_events (
            attempt_id, from_status, to_status, actor_type, actor_id, notes, event_data
          ) values (
            '${attemptId}'::uuid, '${attemptData.status}', '${newAttemptStatus}', 'system', '${userId}'::uuid,
            'Gateway refund ${cfRefund.refund_status}', '${escapedResp}'::jsonb
          );
          commit;
        `;
        this._sql(updateRefundSql);

        return this._json(res, 200, {
          status: newRefundStatus,
          attempt_status: newAttemptStatus,
          refund_id: refundRow.id,
          provider_refund_id: String(cfRefund.cf_refund_id),
          amount_paise: refundRow.amount_paise,
          idempotent_replay: false,
        });
      } catch (err) {
        return this._json(res, 500, { error: err.message });
      }
    }

    // 7. POST /api/webhooks/cashfree (Trusted Webhook Endpoint)
    if (method === 'POST' && url.pathname === '/api/webhooks/cashfree') {
      const { buffer, parsed } = await this._readRaw(req);
      const signature = req.headers['x-webhook-signature'];
      const timestamp = req.headers['x-webhook-timestamp'];

      // Webhook Requirement 1: Header presence check
      if (!timestamp) {
        return this._json(res, 400, { error: 'Missing x-webhook-timestamp' });
      }
      if (!signature) {
        return this._json(res, 401, { error: 'Missing x-webhook-signature' });
      }

      // Webhook Requirement 2: Strict cryptographic HMAC-SHA256 verification over exact raw request bytes
      const signedBuffer = Buffer.concat([Buffer.from(String(timestamp), 'utf8'), buffer]);
      const expectedSignature = createHmac('sha256', this.clientSecret)
        .update(signedBuffer)
        .digest('base64');

      const expectedBuf = Buffer.from(expectedSignature, 'utf8');
      const providedBuf = Buffer.from(String(signature), 'utf8');

      if (expectedBuf.length !== providedBuf.length || !timingSafeEqual(expectedBuf, providedBuf)) {
        return this._json(res, 401, { error: 'Invalid webhook signature' });
      }

      if (!parsed || typeof parsed !== 'object' || !parsed.type) {
        return this._json(res, 400, { error: 'Malformed webhook JSON payload' });
      }

      // Webhook Requirement 3: Crash-resilient idempotent ingestion and processing
      try {
        const eventType = String(parsed.type);
        const cfPaymentId = String(parsed.data?.payment?.cf_payment_id || '');
        const orderId = String(parsed.data?.order?.order_id || parsed.data?.refund?.order_id || '');
        const cfRefundId = String(parsed.data?.refund?.cf_refund_id || '');
        const headerIdemp = req.headers['x-idempotency-key'];
        const eventId = headerIdemp
          ? String(headerIdemp)
          : `evt_${eventType}_${orderId}_${cfPaymentId || cfRefundId || timestamp}`;

        const escapedEventId = eventId.replace(/'/g, "''");
        const escapedEventType = eventType.replace(/'/g, "''");
        const escapedPayload = JSON.stringify(parsed).replace(/'/g, "''");

        const recordSql = `select orders_private.ingest_verified_webhook('cashfree', '${escapedEventId}', '${escapedEventType}', '${escapedPayload}'::jsonb, true);`;
        const recordOut = this._sql(recordSql);
        const recordRes = extractJson(recordOut);

        // CRITICAL (Stage 2 Item 8 & 9): Only treat as completed if processed === true!
        // If status === 'ALREADY_PROCESSED' but processed === false, a prior delivery was ingested
        // and crashed/failed before completion; it MUST be re-verified and processed now!
        if (recordRes.status === 'ALREADY_PROCESSED' && recordRes.processed === true) {
          return this._json(res, 200, {
            status: 'ALREADY_PROCESSED',
            processed: true,
            event_id: eventId,
          });
        }

        const recoveredFromUnprocessed =
          recordRes.status === 'ALREADY_PROCESSED' && recordRes.processed === false;

        // Timestamp age check
        const nowMs = Date.now();
        const tsNum = parseInt(timestamp, 10);
        const ageMs = isNaN(tsNum) ? Infinity : Math.abs(nowMs - tsNum);
        const isDelayed = ageMs > 300000; // > 300 seconds

        // Handle PAYMENT_SUCCESS_WEBHOOK
        if (eventType === 'PAYMENT_SUCCESS_WEBHOOK') {
          if (!orderId || !cfPaymentId) {
            return this._json(res, 400, { error: 'Webhook missing order_id or cf_payment_id' });
          }

          // CRITICAL (Stage 2 Item 10): ALWAYS verify provider payment status before creating an order!
          let gwRes;
          try {
            gwRes = await fetch(`${this.cashfreeGatewayUrl}/pg/orders/${orderId}/payments/${cfPaymentId}`, {
              method: 'GET',
              headers: this._cfHeaders(),
            });
          } catch (netErr) {
            this._sql(
              `update orders_private.payment_webhooks set processing_error = 'GATEWAY_NETWORK_ERROR', processed = false where provider = 'cashfree' and event_id = '${escapedEventId}';`
            );
            return this._json(res, 502, { error: 'Gateway unreachable during payment verification' });
          }

          if (!gwRes.ok) {
            this._sql(
              `update orders_private.payment_webhooks set processing_error = 'GATEWAY_HTTP_${gwRes.status}', processed = false where provider = 'cashfree' and event_id = '${escapedEventId}';`
            );
            return this._json(res, 502, { error: 'Active gateway verification failed for webhook' });
          }

          const gwPayment = await gwRes.json();
          if (gwPayment.payment_status !== 'SUCCESS') {
            this._sql(
              `update orders_private.payment_webhooks set processing_error = 'GATEWAY_STATUS_${gwPayment.payment_status}', processed = false where provider = 'cashfree' and event_id = '${escapedEventId}';`
            );
            return this._json(res, 409, {
              error: `Gateway does not confirm SUCCESS (actual: ${gwPayment.payment_status})`,
            });
          }

          // Authoritative amount from gateway (never blindly trust webhook amount if gateway differs)
          const gwAmountPaise = rupeesDecimalToPaise(gwPayment.payment_amount);
          const webhookAmountPaise = rupeesDecimalToPaise(parsed.data.payment.payment_amount);
          const payloadAmountMatchedGateway = gwAmountPaise === webhookAmountPaise;

          const mappedMethod = this._mapInstrument(gwPayment.payment_group || parsed.data.payment.payment_group);
          const safeOrder = orderId.replace(/'/g, "''");
          const safePayId = cfPaymentId.replace(/'/g, "''");

          // Atomic reconciliation + mark webhook processed = true in a single transaction!
          const atomicReconSql = `
            begin;
            update orders_private.payment_webhooks
            set processed = true,
                processed_at = clock_timestamp(),
                processing_error = null
            where provider = 'cashfree' and event_id = '${escapedEventId}';

            select orders_private.reconcile_captured_payment(
              'cashfree',
              '${safeOrder}',
              '${safePayId}',
              ${gwAmountPaise},
              '${mappedMethod}',
              '${escapedPayload}'::jsonb
            );
            commit;
          `;
          const reconOut = this._sql(atomicReconSql);
          const reconRes = extractJson(reconOut);

          return this._json(res, 200, {
            status: 'PROCESSED',
            processed: true,
            delayed_recovery_verified: isDelayed,
            recovered_from_unprocessed: recoveredFromUnprocessed,
            payload_amount_matched_gateway: payloadAmountMatchedGateway,
            reconciliation: reconRes,
          });
        }

        // Handle PAYMENT_FAILED_WEBHOOK
        if (eventType === 'PAYMENT_FAILED_WEBHOOK') {
          if (!orderId || !cfPaymentId) {
            return this._json(res, 400, { error: 'Webhook missing order_id or cf_payment_id' });
          }

          const gwRes = await fetch(`${this.cashfreeGatewayUrl}/pg/orders/${orderId}/payments/${cfPaymentId}`, {
            method: 'GET',
            headers: this._cfHeaders(),
          });
          if (!gwRes.ok) {
            this._sql(
              `update orders_private.payment_webhooks set processing_error = 'GATEWAY_HTTP_${gwRes.status}', processed = false where provider = 'cashfree' and event_id = '${escapedEventId}';`
            );
            return this._json(res, 502, { error: 'Failed to verify failed payment on gateway' });
          }

          const gwPayment = await gwRes.json();
          if (gwPayment.payment_status === 'FAILED') {
            const reason =
              gwPayment.error_details?.error_description ||
              parsed.data?.error_details?.error_description ||
              gwPayment.payment_message ||
              'PAYMENT_FAILED';
            const failRes = this._recordFailedPaymentInDb(orderId, cfPaymentId, reason, gwPayment, eventId);
            return this._json(res, 200, {
              status: 'PROCESSED',
              processed: true,
              event_type: eventType,
              attempt: failRes,
            });
          }
        }

        // Handle PAYMENT_USER_DROPPED_WEBHOOK or other informational events:
        // Mark webhook processed = true while preserving pending_customer_action on the attempt
        this._sql(
          `update orders_private.payment_webhooks set processed = true, processed_at = clock_timestamp(), processing_error = null where provider = 'cashfree' and event_id = '${escapedEventId}';`
        );

        return this._json(res, 200, {
          status: 'RECORDED',
          processed: true,
          delayed_recovery_verified: isDelayed,
          recovered_from_unprocessed: recoveredFromUnprocessed,
          event_type: eventType,
        });
      } catch (err) {
        return this._json(res, 500, { error: err.message });
      }
    }

    this._json(res, 404, { error: 'Not found' });
  }
}
