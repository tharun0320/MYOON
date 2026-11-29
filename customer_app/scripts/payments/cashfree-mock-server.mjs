// LOCAL TEST TOOLING ONLY. Mock Cashfree PG Service.
// Simulates official Cashfree Payment Gateway APIs (v2023-08-01 and v2025-01-01).
import http from 'node:http';
import { randomBytes, createHmac } from 'node:crypto';

export const MOCK_CLIENT_ID = 'TEST_MYOON_APP_ID_LOCAL_001';
export const MOCK_CLIENT_SECRET = 'TEST_MYOON_SECRET_KEY_LOCAL_MOCK_HASH_999';
export const SUPPORTED_API_VERSIONS = ['2023-08-01', '2025-01-01'];

export class CashfreeMockServer {
  constructor(port = 58401) {
    this.port = port;
    this.server = null;
    this.orders = new Map();
    this.idempotencyMap = new Map();
    this.refunds = new Map();
    this.payments = new Map();
    this.simulateGatewayError = false;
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

  _json(res, statusCode, body, apiVersion = '2025-01-01') {
    const data = Buffer.from(JSON.stringify(body));
    res.writeHead(statusCode, {
      'Content-Type': 'application/json',
      'Content-Length': data.length,
      'x-api-version': apiVersion,
    });
    res.end(data);
  }

  async _readBody(req) {
    const chunks = [];
    for await (const chunk of req) chunks.push(chunk);
    const raw = Buffer.concat(chunks).toString('utf8');
    if (!raw) return { raw: '', parsed: {} };
    try {
      return { raw, parsed: JSON.parse(raw) };
    } catch {
      return { raw, parsed: null };
    }
  }

  _verifyAuth(req, res) {
    const clientId = req.headers['x-client-id'];
    const clientSecret = req.headers['x-client-secret'];
    const version = req.headers['x-api-version'];

    if (!clientId || clientId !== MOCK_CLIENT_ID || !clientSecret || clientSecret !== MOCK_CLIENT_SECRET) {
      this._json(res, 401, {
        message: 'Invalid client credentials',
        code: 'authentication_failed',
        type: 'authentication_error',
      });
      return false;
    }

    if (!version || !SUPPORTED_API_VERSIONS.includes(version)) {
      this._json(res, 400, {
        message: `Unsupported api version: ${version}. Supported: ${SUPPORTED_API_VERSIONS.join(', ')}`,
        code: 'invalid_api_version',
        type: 'api_error',
      });
      return false;
    }

    return true;
  }

  async _handle(req, res) {
    const url = new URL(req.url, `http://${req.headers.host || '127.0.0.1'}`);
    const method = req.method;
    const reqVersion = req.headers['x-api-version'] || '2025-01-01';

    // 1. POST /pg/orders (Create Order)
    if (method === 'POST' && url.pathname === '/pg/orders') {
      if (!this._verifyAuth(req, res)) return;
      const { parsed } = await this._readBody(req);
      if (!parsed || !parsed.order_id || parsed.order_amount === undefined || !parsed.customer_details) {
        return this._json(
          res,
          400,
          {
            message: 'order_id, order_amount and customer_details are required',
            code: 'bad_request',
            type: 'validation_error',
          },
          reqVersion
        );
      }

      const idempotencyKey = req.headers['x-idempotency-key'];
      if (idempotencyKey && this.idempotencyMap.has(idempotencyKey)) {
        return this._json(res, 200, this.idempotencyMap.get(idempotencyKey), reqVersion);
      }

      if (this.orders.has(parsed.order_id)) {
        return this._json(
          res,
          409,
          {
            message: `order_id ${parsed.order_id} already exists`,
            code: 'order_already_exists',
            type: 'invalid_request_error',
          },
          reqVersion
        );
      }

      const amountNum = parseFloat(parsed.order_amount);
      if (isNaN(amountNum) || amountNum <= 0) {
        return this._json(
          res,
          400,
          {
            message: 'order_amount must be greater than 0',
            code: 'invalid_amount',
            type: 'validation_error',
          },
          reqVersion
        );
      }

      // Cashfree 2023-08-01 / 2025-01-01 returns string numeric cf_order_id
      const cfOrderId = String(2149460000 + this.orders.size + 1);
      const paymentSessionId = `session_${randomBytes(24).toString('hex')}`;
      const orderData = {
        cf_order_id: cfOrderId,
        order_id: parsed.order_id,
        entity: 'order',
        order_amount: amountNum,
        order_currency: parsed.order_currency || 'INR',
        order_status: 'ACTIVE',
        payment_session_id: paymentSessionId,
        customer_details: {
          ...parsed.customer_details,
          customer_uid: `54deabb4-ba45-4a60-9e6a-${randomBytes(6).toString('hex')}`,
        },
        order_expiry_time: parsed.order_expiry_time || new Date(Date.now() + 12 * 60 * 1000).toISOString(),
        order_meta: parsed.order_meta || {
          return_url: null,
          notify_url: null,
          payment_methods: null,
        },
        order_note: parsed.order_note || null,
        order_tags: parsed.order_tags || null,
        order_splits: parsed.order_splits || [],
        terminal_data: null,
        created_at: new Date().toISOString(),
      };

      this.orders.set(parsed.order_id, orderData);
      if (idempotencyKey) {
        this.idempotencyMap.set(idempotencyKey, orderData);
      }

      return this._json(res, 200, orderData, reqVersion);
    }

    // 2. GET /pg/orders/:order_id (Get Order Status)
    const orderMatch = url.pathname.match(/^\/pg\/orders\/([^/]+)$/);
    if (method === 'GET' && orderMatch) {
      if (!this._verifyAuth(req, res)) return;
      if (this.simulateGatewayError) {
        return this._json(res, 503, { message: 'Simulated gateway outage', code: 'service_unavailable' }, reqVersion);
      }
      const orderId = decodeURIComponent(orderMatch[1]);
      const order = this.orders.get(orderId);
      if (!order) {
        return this._json(
          res,
          404,
          {
            message: `Order ${orderId} not found`,
            code: 'order_not_found',
            type: 'invalid_request_error',
          },
          reqVersion
        );
      }
      return this._json(res, 200, order, reqVersion);
    }

    // 3a. GET /pg/orders/:order_id/payments/:payment_id (Get Single Payment)
    const singlePaymentMatch = url.pathname.match(/^\/pg\/orders\/([^/]+)\/payments\/([^/]+)$/);
    if (method === 'GET' && singlePaymentMatch) {
      if (!this._verifyAuth(req, res)) return;
      if (this.simulateGatewayError) {
        return this._json(res, 503, { message: 'Simulated gateway outage', code: 'service_unavailable' }, reqVersion);
      }
      const orderId = decodeURIComponent(singlePaymentMatch[1]);
      const paymentId = decodeURIComponent(singlePaymentMatch[2]);
      const list = this.payments.get(orderId) || [];
      const payment = list.find((p) => String(p.cf_payment_id) === String(paymentId));
      if (!payment) {
        return this._json(res, 404, { message: 'Payment not found', code: 'payment_not_found' }, reqVersion);
      }
      return this._json(res, 200, payment, reqVersion);
    }

    // 3b. GET /pg/orders/:order_id/payments (Get Order Payments)
    const paymentsMatch = url.pathname.match(/^\/pg\/orders\/([^/]+)\/payments$/);
    if (method === 'GET' && paymentsMatch) {
      if (!this._verifyAuth(req, res)) return;
      if (this.simulateGatewayError) {
        return this._json(res, 503, { message: 'Simulated gateway outage', code: 'service_unavailable' }, reqVersion);
      }
      const orderId = decodeURIComponent(paymentsMatch[1]);
      const list = this.payments.get(orderId) || [];
      return this._json(res, 200, list, reqVersion);
    }

    // 4a. POST /pg/orders/:order_id/refunds (Create Refund)
    const refundMatch = url.pathname.match(/^\/pg\/orders\/([^/]+)\/refunds$/);
    if (method === 'POST' && refundMatch) {
      if (!this._verifyAuth(req, res)) return;
      const orderId = decodeURIComponent(refundMatch[1]);
      const order = this.orders.get(orderId);
      if (!order) {
        return this._json(res, 404, { message: 'Order not found', code: 'order_not_found' }, reqVersion);
      }

      const { parsed } = await this._readBody(req);
      if (!parsed || !parsed.refund_id || parsed.refund_amount === undefined) {
        return this._json(res, 400, { message: 'refund_id and refund_amount are required' }, reqVersion);
      }

      const idempotencyKey = req.headers['x-idempotency-key'];
      if (idempotencyKey && this.idempotencyMap.has(idempotencyKey)) {
        return this._json(res, 200, this.idempotencyMap.get(idempotencyKey), reqVersion);
      }

      const existingRefunds = this.refunds.get(orderId) || [];
      const existingById = existingRefunds.find((r) => r.refund_id === parsed.refund_id);
      if (existingById) {
        return this._json(res, 200, existingById, reqVersion);
      }

      const payments = this.payments.get(orderId) || [];
      const capturedPayment = payments.find((p) => p.payment_status === 'SUCCESS');
      const maxRefundable = capturedPayment ? capturedPayment.payment_amount : order.order_amount;

      const refundAmount = parseFloat(parsed.refund_amount);
      const totalRefunded = existingRefunds.reduce((sum, r) => sum + r.refund_amount, 0);

      if (totalRefunded + refundAmount > maxRefundable) {
        return this._json(
          res,
          400,
          {
            message: 'Cumulative refund amount exceeds captured amount',
            code: 'refund_amount_exceeded',
            type: 'invalid_request_error',
          },
          reqVersion
        );
      }

      // Cashfree 2023-08-01 / 2025-01-01 uses pure string identifier for cf_refund_id
      const refundData = {
        cf_refund_id: String(41805700 + existingRefunds.length + 1),
        cf_payment_id: capturedPayment ? capturedPayment.cf_payment_id : String(5114910000),
        refund_id: parsed.refund_id,
        order_id: orderId,
        entity: 'refund',
        refund_amount: refundAmount,
        refund_currency: 'INR',
        refund_note: parsed.refund_note || '',
        refund_status: parsed.simulate_pending ? 'PENDING' : 'SUCCESS',
        refund_arn: `ARN_${Date.now()}`,
        refund_charge: 0,
        status_description: parsed.simulate_pending ? 'In Progress' : 'Processed successfully',
        metadata: parsed.metadata || null,
        refund_splits: parsed.refund_splits || [],
        refund_type: 'MERCHANT_INITIATED',
        refund_mode: parsed.refund_speed || 'STANDARD',
        requested_speed: parsed.refund_speed || 'STANDARD',
        processed_speed: parsed.refund_speed || 'STANDARD',
        service_charge: 0.0,
        service_tax: 0.0,
        created_at: new Date().toISOString(),
        processed_at: parsed.simulate_pending ? null : new Date().toISOString(),
      };

      existingRefunds.push(refundData);
      this.refunds.set(orderId, existingRefunds);
      if (idempotencyKey) {
        this.idempotencyMap.set(idempotencyKey, refundData);
      }

      return this._json(res, 200, refundData, reqVersion);
    }

    // 4b. GET /pg/orders/:order_id/refunds/:refund_id (Get Single Refund)
    const singleRefundMatch = url.pathname.match(/^\/pg\/orders\/([^/]+)\/refunds\/([^/]+)$/);
    if (method === 'GET' && singleRefundMatch) {
      if (!this._verifyAuth(req, res)) return;
      const orderId = decodeURIComponent(singleRefundMatch[1]);
      const refundId = decodeURIComponent(singleRefundMatch[2]);
      const existingRefunds = this.refunds.get(orderId) || [];
      const refund = existingRefunds.find((r) => r.refund_id === refundId || r.cf_refund_id === refundId);
      if (!refund) {
        return this._json(res, 404, { message: 'Refund not found', code: 'refund_not_found' }, reqVersion);
      }
      return this._json(res, 200, refund, reqVersion);
    }

    // 4c. GET /pg/orders/:order_id/refunds (List Order Refunds)
    if (method === 'GET' && refundMatch) {
      if (!this._verifyAuth(req, res)) return;
      const orderId = decodeURIComponent(refundMatch[1]);
      const existingRefunds = this.refunds.get(orderId) || [];
      return this._json(res, 200, existingRefunds, reqVersion);
    }

    // ------------------------------------------------------------------------
    // MOCK CONTROL HELPER ENDPOINTS (For Local Test Drivers Only)
    // ------------------------------------------------------------------------

    // 5. POST /mock/set-gateway-unavailable
    if (method === 'POST' && url.pathname === '/mock/set-gateway-unavailable') {
      const { parsed } = await this._readBody(req);
      this.simulateGatewayError = Boolean(parsed?.unavailable);
      return this._json(res, 200, { simulateGatewayError: this.simulateGatewayError });
    }

    // 6. POST /mock/simulate-payment (Simulate checkout outcome: SUCCESS, FAILED, PENDING, USER_DROPPED)
    if (method === 'POST' && url.pathname === '/mock/simulate-payment') {
      const { parsed } = await this._readBody(req);
      const order = this.orders.get(parsed.order_id);
      if (!order) {
        return this._json(res, 404, { message: 'Order not found' });
      }

      const paymentStatus = parsed.payment_status || 'SUCCESS';
      const paymentAmount =
        parsed.payment_amount !== undefined ? parseFloat(parsed.payment_amount) : order.order_amount;

      if (paymentStatus === 'SUCCESS') {
        order.order_status = 'PAID';
      }

      const paymentId = parsed.cf_payment_id || String(5114910000 + Math.floor(Math.random() * 900000));
      const paymentRecord = {
        cf_payment_id: paymentId,
        order_id: order.order_id,
        entity: 'payment',
        payment_status: paymentStatus,
        payment_amount: paymentAmount,
        payment_currency: order.order_currency,
        payment_message:
          parsed.payment_message ||
          (paymentStatus === 'SUCCESS'
            ? 'Transaction Successful'
            : paymentStatus === 'FAILED'
            ? 'Transaction Declined by Bank'
            : paymentStatus === 'USER_DROPPED'
            ? 'User dropped out of payment flow'
            : 'Transaction Pending'),
        payment_time: new Date().toISOString(),
        payment_completion_time: paymentStatus === 'SUCCESS' ? new Date().toISOString() : null,
        bank_reference: paymentStatus === 'SUCCESS' ? `UPI_${Date.now()}` : null,
        auth_id: null,
        is_captured: paymentStatus === 'SUCCESS',
        error_details:
          paymentStatus === 'FAILED' || paymentStatus === 'USER_DROPPED'
            ? {
                error_code: paymentStatus === 'FAILED' ? 'TRANSACTION_DECLINED' : 'USER_DROPPED',
                error_description:
                  parsed.payment_message ||
                  (paymentStatus === 'FAILED'
                    ? 'UPI collect declined by customer bank'
                    : 'Customer closed the payment sheet'),
                error_reason: paymentStatus === 'FAILED' ? 'bank_declined' : 'user_dropped',
                error_source: 'customer',
              }
            : null,
        payment_method: {
          upi: {
            channel: 'intent',
            upi_id: paymentStatus === 'FAILED' ? 'failure@upi' : 'success@upi',
          },
        },
        payment_group: parsed.payment_group || 'upi',
      };

      const list = this.payments.get(order.order_id) || [];
      const existingIdx = list.findIndex((p) => String(p.cf_payment_id) === String(paymentId));
      if (existingIdx >= 0) {
        list[existingIdx] = paymentRecord;
      } else {
        list.push(paymentRecord);
      }
      this.payments.set(order.order_id, list);

      return this._json(res, 200, {
        order,
        payment: paymentRecord,
      });
    }

    // 7. POST /mock/generate-webhook
    if (method === 'POST' && url.pathname === '/mock/generate-webhook') {
      const { parsed } = await this._readBody(req);
      const order = this.orders.get(parsed.order_id);
      if (!order) return this._json(res, 404, { message: 'Order not found' });

      const webhookType = parsed.type || 'PAYMENT_SUCCESS_WEBHOOK';
      const webhookVersion = parsed.webhook_version || '2025-01-01';

      let payments = this.payments.get(order.order_id) || [];
      let payment = payments[payments.length - 1];
      if (!payment || parsed.force_new_payment) {
        const defaultStatus =
          webhookType === 'PAYMENT_FAILED_WEBHOOK'
            ? 'FAILED'
            : webhookType === 'PAYMENT_USER_DROPPED_WEBHOOK'
            ? 'USER_DROPPED'
            : 'SUCCESS';
        const simAmount =
          parsed.payment_amount !== undefined ? parseFloat(parsed.payment_amount) : order.order_amount;
        payment = {
          cf_payment_id: parsed.cf_payment_id || String(5114910000 + Math.floor(Math.random() * 900000)),
          order_id: order.order_id,
          entity: 'payment',
          payment_status: defaultStatus,
          payment_amount: simAmount,
          payment_currency: order.order_currency,
          payment_message:
            defaultStatus === 'SUCCESS'
              ? 'Transaction Successful'
              : defaultStatus === 'FAILED'
              ? 'UPI collect declined by customer bank'
              : 'Customer closed the payment sheet',
          payment_time: new Date().toISOString(),
          bank_reference: defaultStatus === 'SUCCESS' ? `UPI_${Date.now()}` : null,
          auth_id: null,
          error_details:
            defaultStatus !== 'SUCCESS'
              ? {
                  error_code: defaultStatus === 'FAILED' ? 'TRANSACTION_DECLINED' : 'USER_DROPPED',
                  error_description:
                    defaultStatus === 'FAILED'
                      ? 'UPI collect declined by customer bank'
                      : 'Customer closed the payment sheet',
                }
              : null,
          payment_method: {
            upi: {
              channel: 'intent',
              upi_id: defaultStatus === 'FAILED' ? 'failure@upi' : 'success@upi',
            },
          },
          payment_group: parsed.payment_group || 'upi',
        };
        payments.push(payment);
        this.payments.set(order.order_id, payments);
        if (defaultStatus === 'SUCCESS') {
          order.order_status = 'PAID';
        }
      }

      const timestamp = parsed.timestamp || Date.now().toString();
      const payloadObj = {
        data: {
          order: {
            order_id: order.order_id,
            order_amount: order.order_amount,
            order_currency: order.order_currency,
            order_tags: order.order_tags,
          },
          payment: {
            cf_payment_id: payment.cf_payment_id,
            payment_status: payment.payment_status,
            payment_amount:
              parsed.webhook_override_amount !== undefined
                ? parseFloat(parsed.webhook_override_amount)
                : payment.payment_amount,
            payment_currency: payment.payment_currency,
            payment_message: payment.payment_message,
            payment_time: payment.payment_time,
            bank_reference: payment.bank_reference,
            auth_id: payment.auth_id,
            payment_method: payment.payment_method,
            payment_group: payment.payment_group,
          },
          customer_details: order.customer_details,
          error_details: payment.error_details || undefined,
        },
        event_time: new Date().toISOString(),
        type: webhookType,
      };

      const rawPayload = JSON.stringify(payloadObj);
      const signaturePayload = `${timestamp}${rawPayload}`;
      const signature = createHmac('sha256', MOCK_CLIENT_SECRET)
        .update(signaturePayload)
        .digest('base64');

      return this._json(res, 200, {
        rawPayload,
        headers: {
          'x-webhook-signature': parsed.invalid_signature ? 'tampered_invalid_signature==' : signature,
          'x-webhook-timestamp': timestamp,
          'x-webhook-version': webhookVersion,
          'content-type': 'application/json',
        },
      });
    }

    this._json(res, 404, { message: 'Mock endpoint not found' }, reqVersion);
  }
}
