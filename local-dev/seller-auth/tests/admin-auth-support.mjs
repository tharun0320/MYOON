import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createHmac } from 'node:crypto';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { createClient } from '@supabase/supabase-js';

const here = dirname(fileURLToPath(import.meta.url));
export const workdir = join(here, '..');
const root = join(workdir, '..', '..');
const cli = join(root, 'node_modules', 'supabase', 'dist', 'supabase.js');
const db = 'supabase_db_myoon-seller-auth-local';
const origin = 'http://localhost:5175';

execFileSync(process.execPath, [join(workdir, 'scripts', 'guard.mjs')], { stdio: 'inherit' });
const status = JSON.parse(execFileSync(process.execPath, [cli, 'status', '-o', 'json', '--workdir', workdir], {
  encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'],
}));
export const apiUrl = status.API_URL;
export const publicKey = status.PUBLISHABLE_KEY;
assert.equal(apiUrl, 'http://127.0.0.1:54321');
assert.match(publicKey, /^sb_publishable_/);

export const client = () => createClient(apiUrl, publicKey, {
  auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false },
});
export const sql = (query) => execFileSync('docker', ['exec', db, 'psql', '-X', '-v', 'ON_ERROR_STOP=1',
  '-U', 'postgres', '-d', 'postgres', '-Atc', query], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] }).trim();
export const rpc = async (auth, name, args) => {
  const response = await auth.rpc(name, args);
  return { data: response.data, code: response.error?.code, message: response.error?.message, status: response.status };
};
export const edge = async (auth, body) => {
  const token = (await auth.auth.getSession()).data.session?.access_token;
  const headers = { apikey: publicKey, origin, 'content-type': 'application/json' };
  if (token) headers.authorization = 'Bearer ' + token;
  const response = await fetch(apiUrl + '/functions/v1/admin-employee', {
    method: 'POST', headers, body: JSON.stringify(body),
  });
  return { status: response.status, data: await response.json().catch(() => null) };
};

const delay = (ms) => new Promise((resolve) => setTimeout(resolve, ms));
const mailpit = 'http://127.0.0.1:54324';
export async function mailLink(email, path, excludeHashes = []) {
  for (let attempt = 0; attempt < 30; attempt += 1) {
    const list = await fetch(mailpit + '/api/v1/search?query=' + encodeURIComponent('to:"' + email + '"'));
    assert.equal(list.ok, true, 'Mailpit message search');
    const { messages } = await list.json();
    for (const result of messages ?? []) {
      const response = await fetch(mailpit + '/api/v1/message/' + result.ID);
      const { HTML, Text } = await response.json();
      const pattern = /http:\/\/localhost:5175\/[\w-]+\?token_hash=[\w-]+/g;
      const links = String(HTML ?? Text ?? '').match(pattern) ?? [];
      const match = links
        .map((link) => new URL(link))
        .find((item) => item.pathname === path && !excludeHashes.includes(item.searchParams.get('token_hash')));
      if (match) return match;
    }
    await delay(300);
  }
  throw new Error('Expected local employee email was not in Mailpit');
}

export function totp(secret, timestampMs = Date.now()) {
  const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
  const bits = [...secret].map((character) => {
    const value = alphabet.indexOf(character);
    assert.ok(value >= 0, 'Authenticator secret has Base32 characters');
    return value.toString(2).padStart(5, '0');
  }).join('');
  const bytes = Buffer.from((bits.match(/.{8}/g) ?? []).map((value) => Number.parseInt(value, 2)));
  const counter = Buffer.alloc(8);
  counter.writeBigUInt64BE(BigInt(Math.floor(timestampMs / 30_000)));
  const digest = createHmac('sha1', bytes).update(counter).digest();
  const offset = digest.at(-1) & 15;
  return String((digest.readUInt32BE(offset) & 0x7fffffff) % 1_000_000).padStart(6, '0');
}

export async function passwordLogin(email, password) {
  const c = client();
  const result = await c.auth.signInWithPassword({ email, password });
  assert.equal(result.error?.code, undefined, 'Synthetic employee signs in with a password');
  return c;
}

export async function acceptMail(email, password, kind, excludeHashes = []) {
  const link = await mailLink(email, kind === 'invite' ? '/accept-invite' : '/recover-account', excludeHashes);
  const hash = link.searchParams.get('token_hash');
  assert.ok(hash, 'Local invitation or recovery link has a token hash');
  const c = client();
  const result = await c.auth.verifyOtp({ token_hash: hash, type: kind });
  assert.equal(result.error?.code, undefined, 'Auth accepts the local email token');
  const changed = await c.auth.updateUser({ password });
  assert.equal(changed.error?.code, undefined, 'Synthetic employee sets a password');
  await c.auth.signOut({ scope: 'local' });
  return { auth: await passwordLogin(email, password), hash };
}

export async function enroll(c) {
  const result = await c.auth.mfa.enroll({ factorType: 'totp', friendlyName: 'Local test authenticator' });
  assert.equal(result.error?.code, undefined, 'Auth enrolls an actual TOTP factor');
  return { id: result.data.id, secret: result.data.totp.secret };
}

export async function challenge(c, factor, wrong = false) {
  const attempt = await c.auth.mfa.challenge({ factorId: factor.id });
  assert.equal(attempt.error?.code, undefined, 'Auth creates an actual TOTP challenge');
  const valid = totp(factor.secret);
  const code = wrong ? (valid === '000000' ? '111111' : '000000') : valid;
  return c.auth.mfa.verify({ factorId: factor.id, challengeId: attempt.data.id, code });
}

export async function claims(c) {
  const token = (await c.auth.getSession()).data.session.access_token;
  return JSON.parse(Buffer.from(token.split('.')[1], 'base64url').toString('utf8'));
}

