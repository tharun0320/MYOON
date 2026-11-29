import { describe, expect, it } from 'vitest';
import type { SupabaseClient } from '@supabase/supabase-js';
import { isRepositoryError, type ApplicationContent } from '@myoon/contracts';
import { createLocalOnboarding } from './onboarding';

type Listener = (event: string, session: { user: { id: string } } | null) => void;

/** Step 03D regression: a stand-in client that records what the adapter sends. */
function fakeClient(rpcError: { code: string } | null = null) {
  const sent: { name: string; args: Record<string, unknown> | undefined }[] = [];
  const invoked: Record<string, unknown>[] = [];
  let listener: Listener = () => undefined;
  let fail = rpcError;
  const client = {
    rpc: (name: string, args?: Record<string, unknown>) => {
      sent.push({ name, args });
      return Promise.resolve(fail === null ? { data: { result: 'error', code: 'REVISION_MISMATCH' }, error: null } : { data: null, error: fail });
    },
    functions: {
      invoke: (_name: string, options: { body: Record<string, unknown> }) => {
        invoked.push(options.body);
        return Promise.resolve({ data: { result: 'error', code: 'INVALID_CONTENT' }, error: null });
      },
    },
    auth: {
      onAuthStateChange: (fn: Listener) => {
        listener = fn;
        return { data: { subscription: { unsubscribe: () => undefined } } };
      },
    },
  };
  return {
    client: client as unknown as SupabaseClient,
    sent,
    invoked,
    emit: (event: string, userId: string | null) => {
      listener(event, userId === null ? null : { user: { id: userId } });
    },
    setError: (next: { code: string } | null) => {
      fail = next;
    },
  };
}

const content = {} as ApplicationContent;
const save = (repo: ReturnType<typeof createLocalOnboarding>) =>
  repo.applications.save({ applicationId: null, expectedRevision: null, content, requestId: crypto.randomUUID() }).catch(() => undefined);
const lastContent = (sent: { args: Record<string, unknown> | undefined }[]) => sent.at(-1)?.args?.p_content as Record<string, unknown>;

describe('local onboarding adapter (Step 03D)', () => {
  it('treats an expired session (PGRST303) like any other lost session', async () => {
    for (const code of ['42501', 'PGRST301', 'PGRST303']) {
      const repo = createLocalOnboarding(fakeClient({ code }).client);
      const error: unknown = await repo.applications.get().catch((e: unknown) => e);
      expect(isRepositoryError(error) && error.kind).toBe('unauthenticated');
    }
  });

  it('drops held Screen 3 details after a failed save, so a retry cannot resend stale ones', async () => {
    const fake = fakeClient();
    const repo = createLocalOnboarding(fake.client);
    await repo.storeProfile.save({ categories: ['fashion_apparel'], logo: { kind: 'keep' }, storefront: { kind: 'keep' } } as never);
    await save(repo);
    expect(lastContent(fake.sent).storeCategories).toEqual(['fashion_apparel']);
    await save(repo);
    expect(lastContent(fake.sent).storeCategories).toBeUndefined();
  });

  it('drops held details on sign-out and when another account signs in', async () => {
    const fake = fakeClient();
    const repo = createLocalOnboarding(fake.client);
    fake.emit('SIGNED_IN', 'user-a');
    await repo.storeLocation.save({ landmark: 'Near the park', weeklyHours: [] });
    fake.emit('SIGNED_OUT', null);
    await save(repo);
    expect(lastContent(fake.sent).landmark).toBeUndefined();

    fake.emit('SIGNED_IN', 'user-a');
    await repo.storeLocation.save({ landmark: 'Near the park', weeklyHours: [] });
    fake.emit('SIGNED_IN', 'user-b');
    await save(repo);
    expect(lastContent(fake.sent).landmark).toBeUndefined();

    // A token refresh for the same person keeps them.
    await repo.storeLocation.save({ landmark: 'Near the park', weeklyHours: [] });
    fake.emit('TOKEN_REFRESHED', 'user-b');
    await save(repo);
    expect(lastContent(fake.sent).landmark).toBe('Near the park');
  });

  it('offers the non-GST declaration and sends the ticked version with the PAN details', async () => {
    const fake = fakeClient();
    const repo = createLocalOnboarding(fake.client);
    expect(repo.taxIdentity.eligibilityDeclaration?.version).toBe('LOCAL-NONGST-0');
    await repo.taxIdentity.save({ nameAsPerPan: 'Sample Owner', pan: null, enrolmentId: '', eligibilityDeclarationVersion: 'LOCAL-NONGST-0' }).catch(() => undefined);
    expect(fake.invoked.at(-1)?.eligibilityDeclarationVersion).toBe('LOCAL-NONGST-0');
    await repo.taxIdentity.save({ nameAsPerPan: 'Sample Owner', pan: null, enrolmentId: '' }).catch(() => undefined);
    expect(fake.invoked.at(-1)?.eligibilityDeclarationVersion).toBeNull();
  });
});
