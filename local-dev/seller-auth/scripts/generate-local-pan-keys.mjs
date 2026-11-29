#!/usr/bin/env node
/**
 * Step 03B, LOCAL ONLY: creates supabase/functions/.env with two random 32-byte keys for PAN
 * protection (one to encrypt, a separate one for the duplicate-detection HMAC), version 1.
 * Values are never printed. Refuses to overwrite an existing file (rotate by adding a v2 instead).
 * The Supabase CLI loads this file into the Edge Runtime on `supabase start`.
 */
import { randomBytes } from 'node:crypto';
import { existsSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const target = join(dirname(fileURLToPath(import.meta.url)), '..', 'supabase', 'functions', '.env');
if (existsSync(target)) {
  console.log('functions/.env already exists; nothing changed (keys are never overwritten).');
  process.exit(0);
}
const key = () => randomBytes(32).toString('base64');
writeFileSync(
  target,
  [
    '# LOCAL ONLY (Step 03B). Random development keys for PAN protection. Never commit, never copy to hosted.',
    `PAN_ENC_KEY_V1=${key()}`,
    `PAN_HMAC_KEY_V1=${key()}`,
    'PAN_KEY_CURRENT=1',
    '',
  ].join('\n'),
  { mode: 0o600 },
);
console.log('Created functions/.env with new local PAN keys (version 1). Restart the stack to load them.');
