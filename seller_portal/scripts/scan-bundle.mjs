#!/usr/bin/env node
/**
 * Scans the production bundle for secrets and personal data (S0 threat T4).
 * Fails the build if anything matches. Run after `vite build`.
 */
import { readdirSync, readFileSync, statSync } from 'node:fs';
import { join, relative } from 'node:path';

const DIST = new URL('../dist/', import.meta.url).pathname.replace(/^\/([A-Za-z]:)/, '$1');

const RULES = [
  { name: 'service role marker', pattern: /service_role/i },
  { name: 'Supabase secret key prefix', pattern: /sb_secret_/ },
  { name: 'Supabase publishable key prefix (none expected in S1A)', pattern: /sb_publishable_/ },
  { name: 'JWT', pattern: /eyJ[A-Za-z0-9_-]{8,}\.eyJ[A-Za-z0-9_-]{8,}/ },
  { name: 'Supabase project URL (none expected in S1A)', pattern: /[a-z0-9]{20}\.supabase\.(co|in)/ },
  { name: 'secret variable name', pattern: /(SERVICE_ROLE|JWT_SECRET|CASHFREE_(SECRET|CLIENT_SECRET)|CRON_SECRET|x-client-secret)/i },
  { name: 'Indian mobile number', pattern: /(?<![\d.])[6-9]\d{9}(?!\d)/ },
  { name: 'email address other than *.invalid', pattern: /[A-Za-z0-9._%+-]+@(?![A-Za-z0-9.-]*\.invalid\b)(?!yourstore\.in\b)[A-Za-z0-9-]+\.[A-Za-z]{2,}/ },
  { name: 'development test codes control', pattern: /Development only: test codes|Development test codes/ },
  { name: 'fixture preview banner', pattern: /Fixture preview\.|Synthetic stores and orders/ },
  {
    name: 'fixture simulation note',
    pattern: /Fixture preview:|Synthetic orders:|Synthetic Fixtures:|simulated with fixture data|This preview does not create stores|synthetic @fixture\.invalid/,
  },
  { name: 'synthetic fixture OTP code', pattern: /\b246810\b/ },
  { name: 'synthetic fixture email code', pattern: /\b135790\b|This preview sends no email/ },
  { name: 'fixture image note', pattern: /images stay in this browser tab|Preview only — not uploaded|Preview added, not uploaded/ },
  { name: 'synthetic tax identity values or panel', pattern: /ABCZE1234F|TEST0000000001|Development test values|accepts only synthetic test PANs/ },
  { name: 'synthetic bank values or panel', pattern: /000000123456|ZZZZ0000001|Development bank test values|accepts only synthetic test (bank|account)/ },
  { name: 'fixture persona controls', pattern: /Open (?:the )?fixture preview|Fixture preview accounts|Preview as:|preview another status|Development status preview/ },
  { name: 'fixture status note', pattern: /comes from synthetic fixture data|\(sample data\)/ },
  { name: 'fixture persona names', pattern: /Owner of several stores|Applicant awaiting review|Newly approved boutique owner|Counter staff/ },
  { name: 'synthetic fixture store or product id', pattern: /\bdevfx-[a-z0-9-]+/ },
  { name: 'fixture repository marker', pattern: /createFixtureRepositories|createFixtureBackend|fixture\.invalid/ },
  // Step 01B: the local Supabase adapter, its endpoint, keys and synthetic test OTPs are development-only.
  { name: 'local Supabase endpoint', pattern: /(127\.0\.0\.1|localhost|\[::1\]):543\d\d/ },
  { name: 'local Supabase adapter marker', pattern: /createLocalSupabaseRepositories|myoon-seller-local-auth|Local Supabase mode|shouldCreateUser|seller-email-code|seller_registration_start|seller_business_email_verify|seller-tax-identity|PAN_ENC_KEY|PAN_HMAC_KEY|createLocalOnboarding/ },
  { name: 'local demo JWT issuer', pattern: /supabase-demo/ },
  // Step 03D: every local test OTP (5001xx, sellers 101-111) and the local-only document versions.
  { name: 'synthetic local test OTP or number', pattern: /\b5001\d\d\b|9190000001\d\d|90000001\d\d/ },
  { name: 'local-only agreement or declaration version', pattern: /LOCAL-(DRAFT|NONGST)-\d/ },
];

function walk(dir) {
  return readdirSync(dir).flatMap((entry) => {
    const full = join(dir, entry);
    return statSync(full).isDirectory() ? walk(full) : [full];
  });
}

const files = walk(DIST);
const textFiles = files.filter((file) => /\.(js|css|html|json|txt|svg)$/.test(file));
const maps = files.filter((file) => file.endsWith('.map'));
const findings = [];

for (const file of textFiles) {
  const content = readFileSync(file, 'utf8');
  for (const rule of RULES) {
    const match = content.match(rule.pattern);
    if (match) {
      const start = Math.max(0, (match.index ?? 0) - 30);
      findings.push(`${relative(DIST, file)}: ${rule.name}: …${content.slice(start, (match.index ?? 0) + match[0].length + 30)}…`);
    }
  }
}
for (const map of maps) findings.push(`${relative(DIST, map)}: source map present in production output`);
// The fixture repositories are a dynamic import; in a release build that import must be gone.
for (const file of files) {
  if (/(^|[\\/])fixtures[-.][^\\/]*\.js$/.test(file)) findings.push(`${relative(DIST, file)}: fixture backend chunk in production output`);
  if (/(^|[\\/])(local-supabase|supabase)[-.][^\\/]*\.js$/i.test(file)) findings.push(`${relative(DIST, file)}: local Supabase chunk in production output`);
}

console.log(`Scanned ${String(textFiles.length)} files in dist/ against ${String(RULES.length)} rules.`);
if (findings.length > 0) {
  console.error('Bundle scan FAILED:');
  for (const finding of findings) console.error(`  - ${finding}`);
  process.exit(1);
}
console.log('Bundle scan passed: no secrets, keys, Supabase URLs, phone numbers or real email addresses found.');
