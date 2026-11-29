/**
 * seller-tax-identity (Step 03B, LOCAL ONLY): saves the PAN of a seller without GST.
 *
 * The PAN is encrypted HERE, before the database sees it (ADR-010):
 * - AES-256-GCM with a fresh random 12-byte nonce per encryption, bound (as associated data) to
 *   the seller and the key version, so a ciphertext copied to another seller fails to decrypt;
 * - a SEPARATE key computes an HMAC-SHA-256, so the same PAN on two applications can be spotted
 *   without decrypting anything;
 * - both keys are versioned (PAN_KEY_CURRENT) for rotation.
 * The database stores only ciphertext, nonce, versions, HMAC and the last FOUR characters for the
 * mask (••••••234F, Step 03D). Nothing here logs the PAN, and the reply contains only the masked value.
 */
import { CORS, phoneSessionCaller, reply, serviceRpc, SERVICE_KEY, SUPABASE_URL } from '../_shared/caller.ts';

const PAN = /^[A-Z]{5}[0-9]{4}[A-Z]$/;
const ENROLMENT = /^[A-Z0-9]{1,20}$/;
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const KEY_VERSION = Number(Deno.env.get('PAN_KEY_CURRENT') ?? '0');

const fromBase64 = (value: string) => Uint8Array.from(atob(value), (c) => c.charCodeAt(0));
const hex = (bytes: Uint8Array) => '\\x' + Array.from(bytes, (b) => b.toString(16).padStart(2, '0')).join('');

function keyBytes(kind: 'ENC' | 'HMAC', version: number): Uint8Array | null {
  const raw = Deno.env.get(`PAN_${kind}_KEY_V${String(version)}`);
  if (raw === undefined) return null;
  const bytes = fromBase64(raw);
  return bytes.length === 32 ? bytes : null;
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers: CORS });
  if (req.method !== 'POST') return reply(405, { result: 'method_not_allowed' });
  const encKey = keyBytes('ENC', KEY_VERSION);
  const hmacKey = keyBytes('HMAC', KEY_VERSION);
  if (encKey === null || hmacKey === null || SUPABASE_URL === '' || SERVICE_KEY === '') return reply(503, { result: 'tax_identity_not_configured' });

  const caller = await phoneSessionCaller(req);
  if (caller instanceof Response) return caller;

  const body = (await req.json().catch(() => ({}))) as Record<string, unknown>;
  const name = typeof body.nameAsPerPan === 'string' ? body.nameAsPerPan.trim() : '';
  const pan = typeof body.pan === 'string' ? body.pan.trim().toUpperCase() : null;
  const enrolmentId = typeof body.enrolmentId === 'string' ? body.enrolmentId.trim().toUpperCase() : '';
  const requestId = typeof body.requestId === 'string' ? body.requestId : '';
  const expectedRevision = typeof body.expectedRevision === 'number' ? body.expectedRevision : -1;
  // Step 03D: the non-GST eligibility declaration version the seller accepted (the database checks it).
  const declaration = typeof body.eligibilityDeclarationVersion === 'string' ? body.eligibilityDeclarationVersion : null;
  if (!UUID.test(requestId) || !Number.isInteger(expectedRevision) || expectedRevision < 0) return reply(400, { result: 'error', code: 'INVALID_REQUEST' });
  if (name.length < 1 || name.length > 200) return reply(200, { result: 'error', code: 'INVALID_CONTENT' });
  if (pan !== null && !PAN.test(pan)) return reply(200, { result: 'error', code: 'INVALID_CONTENT' });
  if (enrolmentId !== '' && !ENROLMENT.test(enrolmentId)) return reply(200, { result: 'error', code: 'INVALID_CONTENT' });
  // LOCAL TEST GUARD (remove for hosted): no real identity can be entered on this machine. A real
  // PAN's 4th letter is its holder type and is never Z; local enrolment IDs must start with TEST.
  if (pan !== null && pan.charAt(3) !== 'Z') return reply(200, { result: 'error', code: 'PAN_NOT_SYNTHETIC' });
  if (enrolmentId !== '' && !enrolmentId.startsWith('TEST')) return reply(200, { result: 'error', code: 'ENROLMENT_NOT_SYNTHETIC' });

  let protectedPan: Record<string, unknown> = {
    p_pan_ciphertext: null, p_pan_nonce: null, p_pan_key_version: null, p_pan_hmac: null, p_pan_hmac_key_version: null, p_pan_last4: null,
  };
  if (pan !== null) {
    const nonce = crypto.getRandomValues(new Uint8Array(12));
    const aesKey = await crypto.subtle.importKey('raw', encKey, 'AES-GCM', false, ['encrypt']);
    const aad = new TextEncoder().encode(`myoon-pan-v1|${caller.userId}|${String(KEY_VERSION)}`);
    const ciphertext = new Uint8Array(
      await crypto.subtle.encrypt({ name: 'AES-GCM', iv: nonce, additionalData: aad, tagLength: 128 }, aesKey, new TextEncoder().encode(pan)),
    );
    const macKey = await crypto.subtle.importKey('raw', hmacKey, { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
    const mac = new Uint8Array(await crypto.subtle.sign('HMAC', macKey, new TextEncoder().encode(`myoon-pan-hmac-v1|${pan}`)));
    protectedPan = {
      p_pan_ciphertext: hex(ciphertext), p_pan_nonce: hex(nonce), p_pan_key_version: KEY_VERSION,
      p_pan_hmac: hex(mac), p_pan_hmac_key_version: KEY_VERSION, p_pan_last4: pan.slice(6),
    };
  }

  const saved = await serviceRpc('seller_tax_identity_put', {
    p_user: caller.userId, p_expected_revision: expectedRevision, p_request_id: requestId,
    p_name_as_per_pan: name, p_enrolment_id: enrolmentId, p_eligibility_declaration_version: declaration, ...protectedPan,
  });
  if (!saved.ok) return reply(500, { result: 'error', code: 'UNAVAILABLE' });
  return reply(200, (await saved.json()) as Record<string, unknown>);
});
