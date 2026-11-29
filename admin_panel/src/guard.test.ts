import { describe, expect, it } from 'vitest';
import { adminConfig, readPasswordLink } from './guard';

const origin = 'http://localhost:5175';
const url = 'http://127.0.0.1:54321';
const key = 'sb_publishable_LocalKey123';

describe('local admin configuration', () => {
  it('requires the dedicated origin and a loopback API with a publishable key', () => {
    expect(adminConfig(origin, url, key)).toEqual({ url, key });
    expect(adminConfig('http://127.0.0.1:5175', url, key)).toBeNull();
    expect(adminConfig('http://localhost:5174', url, key)).toBeNull();
    expect(adminConfig(origin, 'https://other.supabase.co', key)).toBeNull();
    expect(adminConfig(origin, 'http://localhost:54321@other.example', key)).toBeNull();
    expect(adminConfig(origin, `${url}/rest/v1`, key)).toBeNull();
    expect(adminConfig(origin, url, 'sb_secret_LocalKey123')).toBeNull();
    expect(adminConfig(origin, url, undefined)).toBeNull();
  });
});

describe('employee password links', () => {
  it('scrubs the browser URL before handing an invitation token to Auth', () => {
    const visited = new URL(`${origin}/accept-invite?token_hash=synthetic-token&other=remove#access_token=remove`);
    const replaced: string[] = [];
    expect(readPasswordLink(visited, (path) => replaced.push(path))).toEqual({ type: 'invite', tokenHash: 'synthetic-token' });
    expect(replaced).toEqual(['/accept-invite']);
  });

  it('rejects duplicate tokens without keeping them in the URL', () => {
    const visited = new URL(`${origin}/recover-account?token_hash=one&token_hash=two`);
    const replaced: string[] = [];
    expect(readPasswordLink(visited, (path) => replaced.push(path))).toEqual({ type: 'recovery', tokenHash: null });
    expect(replaced).toEqual(['/recover-account']);
  });
});
