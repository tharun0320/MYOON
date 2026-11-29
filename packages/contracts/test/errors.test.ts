import { describe, expect, it } from 'vitest';
import { RepositoryError, describeRepositoryError, isRepositoryError, repositoryErrorFromSqlState } from '../src';

describe('repository error mapping', () => {
  it.each([
    ['42501', 'unauthorised', false],
    ['22023', 'invalid', false],
    ['55000', 'business_rule', false],
    ['40001', 'conflict', true],
    ['40P01', 'conflict', true],
  ] as const)('maps %s to %s', (sqlState, kind, retryable) => {
    const error = repositoryErrorFromSqlState(sqlState, 'x');
    expect(error.kind).toBe(kind);
    expect(error.retryable).toBe(retryable);
    expect(error.sqlState).toBe(sqlState);
  });

  it('fails closed for unknown SQLSTATEs', () => {
    const error = repositoryErrorFromSqlState('XX000', 'boom');
    expect(error.kind).toBe('unknown');
    expect(error.retryable).toBe(false);
  });

  it('narrows with the type guard and describes every kind', () => {
    const error = new RepositoryError('unreachable', 'offline');
    expect(isRepositoryError(error)).toBe(true);
    expect(isRepositoryError(new Error('x'))).toBe(false);
    expect(describeRepositoryError(error).title).toBe('Could not reach MYOON');
  });
});
