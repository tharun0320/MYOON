import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';

const script = fileURLToPath(new URL('bootstrap-admin.mjs', import.meta.url));

function run(...args) {
  // The Docker host override stops both commands at preflight before any database or Auth calls.
  const env = { ...process.env, DOCKER_HOST: 'tcp://127.0.0.1:1' };
  return spawnSync(process.execPath, ['--disable-warning=MODULE_TYPELESS_PACKAGE_JSON', script, ...args], {
    env,
    encoding: 'utf8',
    timeout: 5_000,
  });
}

test('owner recovery requires an exact synthetic email and a reason', () => {
  for (const args of [
    ['--recover', 'owner@example.com', 'Synthetic identity review'],
    ['--recover', 'owner@myoon.test', 'Synthetic identity review'],
    ['--recover', 'owner@myoon-admin.test'],
    ['--recover', 'owner@myoon-admin.test', 'x'],
  ]) {
    const reply = run(...args);
    assert.equal(reply.status, 1);
    assert.match(reply.stderr, /--recover employee@myoon-admin\.test "identity verification reason"/);
    assert.doesNotMatch(reply.stderr, /Docker context/);
  }
});

test('new recovery and original invite both fail closed with a Docker host override', () => {
  for (const args of [
    ['owner@myoon-admin.test'],
    ['--recover', 'owner@myoon-admin.test', 'Synthetic identity review'],
  ]) {
    const reply = run(...args);
    assert.equal(reply.status, 1);
    assert.match(reply.stderr, /local Docker context without a DOCKER_HOST override/);
    assert.equal(reply.stdout, '');
  }
});
