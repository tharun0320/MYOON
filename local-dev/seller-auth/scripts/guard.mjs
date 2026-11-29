#!/usr/bin/env node
/**
 * Refuses to run the local seller-auth stack unless it is provably local-only (Step 01B).
 * Run before every Supabase CLI command for this workdir (the seller_portal `local:*` scripts do).
 *
 * Fails when:
 *  - the workdir is linked to any hosted project (.temp/project-ref or linked-project.json);
 *  - a supabase/migrations folder holds files (db push would have something to send);
 *  - Supabase access credentials are in the environment (the CLI could reach a hosted project);
 *  - config.toml enables an SMS provider with anything but non-functional placeholders, names the hosted project, or maps test OTPs to
 *    anything except the synthetic +91 90000 001xx range.
 */
import { existsSync, readdirSync, readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const HOSTED_REF = 'lwjkngivfhgkliqiucwv';
const PLACEHOLDER = 'LOCAL-PLACEHOLDER-NO-SMS';
const root = join(dirname(fileURLToPath(import.meta.url)), '..', 'supabase');
const problems = [];

for (const linkFile of ['.temp/project-ref', '.temp/linked-project.json']) {
  if (existsSync(join(root, linkFile))) problems.push(`workdir is linked (${linkFile} exists): run \`supabase unlink\``);
}
const migrations = join(root, 'migrations');
if (existsSync(migrations) && readdirSync(migrations).length > 0) problems.push('supabase/migrations has files; seller SQL must stay in seller/ as seeds');
for (const name of ['SUPABASE_ACCESS_TOKEN', 'SUPABASE_DB_PASSWORD', 'SUPABASE_PROJECT_ID']) {
  if (process.env[name]) problems.push(`${name} is set; unset it so the CLI cannot reach a hosted project`);
}

const config = readFileSync(join(root, 'config.toml'), 'utf8');
if (config.includes(HOSTED_REF)) problems.push('config.toml mentions the hosted project ref');
if (!/^project_id = "myoon-seller-auth-local"$/m.test(config)) problems.push('config.toml project_id is not myoon-seller-auth-local');
for (const provider of ['twilio', 'twilio_verify', 'messagebird', 'textlocal', 'vonage']) {
  const section = config.match(new RegExp(`^\\[auth\\.sms\\.${provider}\\]([\\s\\S]*?)(?=^\\[)`, 'm'));
  if (!section || !/^\s*enabled\s*=\s*true/m.test(section[1])) continue;
  // Supabase needs an enabled provider before local test numbers work. The only one allowed is
  // Twilio with the documented non-functional placeholders, which can never send an SMS.
  const fields = [...section[1].matchAll(/^\s*(account_sid|message_service_sid|auth_token)\s*=\s*"([^"]*)"/gm)];
  const placeholdersOnly = provider === 'twilio' && fields.length === 3 && fields.every((m) => m[2] === PLACEHOLDER);
  if (!placeholdersOnly) problems.push(`SMS provider ${provider} is enabled with non-placeholder settings`);
}
const testOtp = config.match(/^\[auth\.sms\.test_otp\]\n([\s\S]*?)(?=^\s*$|^\[)/m);
for (const line of (testOtp?.[1] ?? '').split('\n').filter((l) => /^\s*\d/.test(l))) {
  if (!/^\s*9190000001\d\d\s*=\s*"\d{6}"\s*$/.test(line)) problems.push(`test OTP outside the synthetic range: ${line.trim().slice(0, 14)}…`);
}

// Step 02B: email may only ever reach the local Mailpit container.
const edgeSecrets = config.match(/^\[edge_runtime\.secrets\]\n([\s\S]*?)(?=^\[)/m)?.[1] ?? '';
if (!/^MAIL_PROVIDER = "mailpit"$/m.test(edgeSecrets)) problems.push('edge_runtime.secrets MAIL_PROVIDER must be "mailpit"');
if (!/^MAILPIT_URL = "http:\/\/supabase_inbucket_myoon-seller-auth-local:8025"$/m.test(edgeSecrets)) problems.push('edge_runtime.secrets MAILPIT_URL must be the local Mailpit container');
if (/RESEND|SMTP|api_key|apikey|token/i.test(edgeSecrets)) problems.push('edge_runtime.secrets may not hold any mail credential');
if (/^\[auth\.email\.smtp\][\s\S]*?^\s*enabled\s*=\s*true/m.test(config)) problems.push('[auth.email.smtp] must stay off: local Auth mail goes to Mailpit only');
for (const fn of ['seller-email-code', 'seller-tax-identity', 'admin-employee']) {
  if (!new RegExp(`^\\[functions\\.${fn}\\]\\nenabled = true\\nverify_jwt = true$`, 'm').test(config)) problems.push(`${fn} must keep verify_jwt = true`);
}
const redirects = config.match(/^additional_redirect_urls = (.*)$/m)?.[1];
const localRedirects = ['http://localhost:5174', 'http://localhost:5175/accept-invite', 'http://localhost:5175/recover-account'];
try {
  if (JSON.stringify(JSON.parse(redirects ?? 'null')) !== JSON.stringify(localRedirects)) {
    problems.push('Auth redirects must stay scoped to the approved local seller and employee callbacks');
  }
} catch {
  problems.push('Auth redirect configuration is invalid');
}
for (const name of ['RESEND_API_KEY', 'SMTP_PASS', 'SMTP_PASSWORD']) {
  if (process.env[name]) problems.push(`${name} is set; external email delivery is not allowed locally`);
}
const functionsDir = join(root, 'functions');
for (const file of existsSync(functionsDir) ? readdirSync(functionsDir, { recursive: true }) : []) {
  const full = join(functionsDir, String(file));
  // Step 03B: exactly one env file is allowed, functions/.env, holding only the local PAN keys.
  if (/\.env/i.test(String(file)) && String(file) !== '.env') problems.push(`functions/${String(file)}: only functions/.env is allowed`);
  if (String(file) === '.env') {
    for (const line of readFileSync(full, 'utf8').split(/\r?\n/).filter((l) => l.trim() !== '' && !l.startsWith('#'))) {
      if (!/^PAN_(ENC|HMAC)_KEY_V[1-9][0-9]*=[A-Za-z0-9+/]{43}=$/.test(line) && !/^PAN_KEY_CURRENT=[1-9][0-9]*$/.test(line)) {
        problems.push(`functions/.env may hold only PAN key entries (found: ${line.split('=')[0]})`);
      }
    }
  }
  if (/\.(ts|js|mjs)$/.test(String(file)) && /api\.resend\.com|smtp\.|sendgrid|mailgun/i.test(readFileSync(full, 'utf8'))) {
    problems.push(`functions/${String(file)} references an external mail service`);
  }
}

if (problems.length > 0) {
  console.error('Local seller-auth guard FAILED:');
  for (const p of problems) console.error(`  - ${p}`);
  process.exit(1);
}
console.log('Local seller-auth guard passed: unlinked, no migrations, SMS placeholders only, synthetic test OTPs, email to local Mailpit only, PAN keys local only.');
