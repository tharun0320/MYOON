#!/usr/bin/env node
import { execFileSync } from 'node:child_process';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { adminOrigin, inviteEmployeeAuthUser, isLocalEmployeeEmail, isUuid, recoverEmployeeAuthUser } from '../supabase/functions/admin-employee/auth.ts';

const scripts = dirname(fileURLToPath(import.meta.url));
const workdir = resolve(scripts, '..');
const cli = resolve(workdir, '../../node_modules/supabase/dist/supabase.js');
const project = 'myoon-seller-auth-local';
const apiUrl = 'http://127.0.0.1:54321';
const mailpit = 'http://127.0.0.1:54324';

function command(executable, args, options = {}) {
  return execFileSync(executable, args, {
    encoding: 'utf8', stdio: ['pipe', 'pipe', 'pipe'], timeout: 20_000, ...options,
  }).trim();
}

function samePath(left, right) {
  if (typeof left !== 'string') return false;
  // The Docker label is written by the same CLI on the host that runs this script.
  return process.platform === 'win32' ? resolve(left).toLowerCase() === right.toLowerCase() : resolve(left) === right;
}

function readLocalStack(mode) {
  command(process.execPath, [join(scripts, 'guard.mjs')]);
  if (process.env.DOCKER_HOST) throw new Error('Use a local Docker context without a DOCKER_HOST override.');
  const context = command('docker', ['context', 'show']);
  const endpoint = command('docker', ['context', 'inspect', context, '--format', '{{.Endpoints.docker.Host}}']);
  if (!/^(?:npipe:\/\/\/\/\.\/pipe\/[A-Za-z0-9_]+|unix:\/\/\/[^\s]+\.sock)$/.test(endpoint)) {
    throw new Error('The active Docker context must use a local named pipe or Unix socket.');
  }

  const docker = (args, options) => command('docker', ['--context', context, ...args], options);
  const database = `supabase_db_${project}`;
  const [labels, auth] = [
    docker(['inspect', database, '--format', '{{json .Config.Labels}}']),
    docker(['inspect', `supabase_auth_${project}`, '--format', '{{json .Config.Env}}']),
  ].map((reply) => JSON.parse(reply));
  if (labels['com.supabase.cli.project'] !== project || !samePath(labels['com.supabase.cli.workdir'], workdir)) {
    throw new Error('The running database is not the guarded seller-auth workdir.');
  }
  const allowList = auth.find((entry) => entry.startsWith('GOTRUE_URI_ALLOW_LIST='))?.split('=')[1]?.split(',') ?? [];
  const recovery = mode === 'recover';
  const callback = recovery ? '/recover-account' : '/accept-invite';
  const template = recovery ? 'RECOVERY' : 'INVITE';
  if (!auth.includes(`GOTRUE_SMTP_HOST=supabase_inbucket_${project}`) || !auth.includes('GOTRUE_SMTP_PORT=1025')
    || !allowList.includes(`${adminOrigin}${callback}`) || !auth.includes('GOTRUE_MFA_TOTP_VERIFY_ENABLED=true')
    || !auth.includes('GOTRUE_MFA_TOTP_ENROLL_ENABLED=true')
    || !auth.some((entry) => entry.startsWith(`GOTRUE_MAILER_TEMPLATES_${template}=http://supabase_kong_${project}:`))) {
    throw new Error(`Start the guarded local stack with the Admin ${mode === 'recover' ? 'recovery' : 'invite'} callback, TOTP and Mailpit enabled.`);
  }

  const status = JSON.parse(command(process.execPath, [cli, 'status', '-o', 'json', '--workdir', workdir]));
  const key = recovery ? status.ANON_KEY : status.SERVICE_ROLE_KEY;
  if (status.API_URL !== apiUrl || status.MAILPIT_URL !== mailpit || typeof key !== 'string' || !key) {
    throw new Error('The local CLI did not report the expected Auth and Mailpit endpoints.');
  }
  return {
    key,
    ownerSql(sql, variables) {
      const bindings = Object.entries(variables).map(([name, value]) => `--set=${name}=${value}`);
      const reply = docker(['exec', '-i', database, 'psql', '-XAtq', '-U', 'postgres', '-d', 'postgres',
        '--set=ON_ERROR_STOP=1', ...bindings], { input: `${sql}\n` });
      return JSON.parse(reply);
    },
  };
}

async function bootstrap(email) {
  const { key, ownerSql } = readLocalStack('invite');
  const reservation = ownerSql("select admin_private.reserve_bootstrap(:'email');", { email });
  if (reservation.email !== email || !isUuid(reservation.operationId)) {
    throw new Error('The database did not return a valid first-employee reservation.');
  }

  let userId = reservation.userId;
  if (userId === null) {
    const nonce = reservation.deliveryNonce;
    if (typeof nonce !== 'string' || nonce.length === 0) throw new Error('The reservation is missing its delivery nonce.');
    const response = await inviteEmployeeAuthUser(fetch, apiUrl, key, email, nonce).catch(() => null);
    if (!response?.ok) {
      throw new Error('Local Auth did not confirm invitation delivery. Retry with the same email to reconcile the reservation.');
    }
    userId = (await response.json()).id;
  }
  if (!isUuid(userId)) throw new Error('Local Auth did not return an employee identity.');

  const binding = ownerSql("select admin_private.bind_invite(:'operation_id'::uuid, :'user_id'::uuid, true);", {
    operation_id: reservation.operationId,
    user_id: userId,
  });
  if (binding.operationId !== reservation.operationId || binding.userId !== userId || binding.email !== email) {
    throw new Error('The database did not confirm the employee identity binding.');
  }
  console.log(`First Super Admin invitation ready in local Mailpit at ${mailpit}. Open it to set a password, then sign in and enroll TOTP.`);
}

async function recoverOwner(email, reason) {
  const { key, ownerSql } = readLocalStack('recover');
  const reservation = ownerSql("select admin_private.reserve_owner_recovery(:'email', :'reason');", { email, reason });
  if (reservation.email !== email || !isUuid(reservation.operationId) || !isUuid(reservation.userId)) {
    throw new Error('The database did not confirm recovery for the sole Super Admin.');
  }

  const response = await recoverEmployeeAuthUser(fetch, apiUrl, key, email).catch(() => null);
  if (!response?.ok) {
    throw new Error('Local Auth did not confirm recovery delivery. Retry with the same email and reason.');
  }
  console.log(`Super Admin recovery email ready in local Mailpit at ${mailpit}. Set a new password, then sign in and enroll TOTP.`);
}

const args = process.argv.slice(2);
const recovery = args[0] === '--recover';
const email = recovery ? args[1] : args[0]?.trim().toLowerCase();
const reason = args[2]?.trim() ?? '';
const validRecovery = args.length === 3 && reason.length >= 3 && reason.length <= 160 && !/[\u0000-\u001f\u007f-\u009f]/.test(reason);
if (!isLocalEmployeeEmail(email) || (recovery ? !validRecovery : args.length !== 1)) {
  console.error(`Usage
  node local-dev/seller-auth/scripts/bootstrap-admin.mjs employee@myoon-admin.test
  node local-dev/seller-auth/scripts/bootstrap-admin.mjs --recover employee@myoon-admin.test "identity verification reason"`);
  process.exitCode = 1;
} else {
  try {
    if (recovery) await recoverOwner(email, reason);
    else await bootstrap(email);
  } catch (error) {
    // Child-process failures can carry stdout or stderr. Only report our own operation messages.
    const message = error instanceof Error && !('status' in error) && !(error instanceof SyntaxError)
      ? error.message : 'The guarded stack or database rejected the operation. Check stack status and the Super Admin account.';
    console.error(message);
    process.exitCode = 1;
  }
}
