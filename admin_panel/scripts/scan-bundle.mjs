import { readdirSync, readFileSync } from 'node:fs';
import { join, relative } from 'node:path';
import { fileURLToPath } from 'node:url';

const dist = fileURLToPath(new URL('../dist/', import.meta.url));
const rules = [
  ['Supabase credential', /\bsb_(?:secret|publishable)_[A-Za-z0-9_-]{8,}\b/],
  ['serialized JWT', /\beyJ[A-Za-z0-9_-]{8,}\.eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\b/],
  ['privileged credential marker', /\b(?:service_role|jwt_secret|pan_enc_key|pan_hmac_key|supabase_secret_key)\b/i],
  ['Supabase API endpoint', /(?:127\.0\.0\.1|localhost|\[::1\]):543\d\d\b|\b[a-z0-9]{20}\.supabase\.(?:co|in)\b/i],
  ['admin environment value or adapter', /\b(?:VITE_MYOON_ADMIN_[A-Z_]+|__ADMIN_SUPABASE_[A-Z_]+__|myoon-local-employee-session)\b/],
  ['PAN or GSTIN identity', /\b(?:[A-Z]{5}\d{4}[A-Z]|\d{2}[A-Z]{5}\d{4}[A-Z][1-9A-Z]Z[0-9A-Z])\b/],
  ['seller synthetic credentials', /\b(?:TEST0000000001|000000123456|ZZZZ0000001|5001\d\d|246810|135790)\b/],
];

const decoder = new TextDecoder('utf-8', { fatal: true });
const findings = [];
let textFiles = 0;
for (const entry of readdirSync(dist, { recursive: true, withFileTypes: true })) {
  if (!entry.isFile()) continue;
  const file = join(entry.parentPath, entry.name);
  const name = relative(dist, file);
  if (name.endsWith('.map')) findings.push(`${name}: source map`);
  const bytes = readFileSync(file);
  let content;
  try {
    content = decoder.decode(bytes);
  } catch {
    continue;
  }
  textFiles += 1;
  for (const [label, pattern] of rules) {
    if (pattern.test(content)) findings.push(`${name}: ${label}`);
  }
}

if (textFiles === 0 || findings.length > 0) {
  console.error(['Admin build bundle scan failed.', ...findings].join('\n'));
  process.exitCode = 1;
} else {
  console.log(`Admin build bundle scan passed (${textFiles} text assets).`);
}
