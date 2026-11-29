import { readBackendMode } from './config';

describe('readBackendMode', () => {
  it('uses the real (fail-closed) backend when nothing is configured', () => {
    expect(readBackendMode(undefined)).toBe('supabase');
    expect(readBackendMode(undefined, { prod: false, mode: 'development' })).toBe('supabase');
    expect(readBackendMode(undefined, { prod: false, mode: 'test' })).toBe('supabase');
  });

  it('never guesses fixtures from an unknown value', () => {
    expect(readBackendMode('production', { prod: false, mode: 'development' })).toBe('supabase');
    expect(readBackendMode('FIXTURES', { prod: false, mode: 'development' })).toBe('supabase');
  });

  it('turns fixtures on in development only when asked for explicitly', () => {
    expect(readBackendMode('fixtures', { prod: false, mode: 'development' })).toBe('fixtures');
    expect(readBackendMode('supabase', { prod: false, mode: 'development' })).toBe('supabase');
  });

  it('never uses fixtures in a production build', () => {
    expect(readBackendMode(undefined, { prod: true, mode: 'production' })).toBe('supabase');
    expect(readBackendMode('fixtures', { prod: true, mode: 'production' })).toBe('supabase');
    expect(readBackendMode('fixtures', { prod: true, mode: 'staging' })).toBe('supabase');
  });

  it('uses fixtures in the explicit fixture-preview mode, built or served', () => {
    expect(readBackendMode(undefined, { prod: true, mode: 'fixtures' })).toBe('fixtures');
    expect(readBackendMode(undefined, { prod: false, mode: 'fixtures' })).toBe('fixtures');
  });
});

describe('readBackendMode: local Supabase (Step 01B)', () => {
  it('uses local Supabase in development only when asked for', () => {
    expect(readBackendMode('local-supabase', { prod: false, mode: 'development' })).toBe('local-supabase');
    expect(readBackendMode(undefined, { prod: false, mode: 'local-supabase' })).toBe('local-supabase');
  });

  it('never uses local Supabase in a production build', () => {
    expect(readBackendMode('local-supabase', { prod: true, mode: 'production' })).toBe('supabase');
    expect(readBackendMode(undefined, { prod: true, mode: 'local-supabase' })).toBe('supabase');
  });
});
