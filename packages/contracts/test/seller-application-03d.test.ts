import { describe, expect, it } from 'vitest';
import { ApplicationFieldIssueSchema, ReviewerFeedbackSchema, maskPanLike, stepOfField } from '../src';

describe('reviewer feedback contract (Step 03D)', () => {
  it('accepts every field a reviewer may point at, including the v2 fields and PAN details', () => {
    for (const field of ['storeCategories', 'landmark', 'weeklyHours', 'pan', 'enrolmentId', 'gstin']) {
      expect(ApplicationFieldIssueSchema.safeParse({ field, message: 'Please check this.' }).success).toBe(true);
    }
    expect(ApplicationFieldIssueSchema.safeParse({ field: 'password', message: 'x' }).success).toBe(false);
  });

  it('hides anything shaped like a PAN, including the PAN inside a GSTIN', () => {
    expect(maskPanLike('Your PAN ABCZE1234F does not match')).toBe('Your PAN [hidden] does not match');
    expect(maskPanLike('GSTIN 33abcze1234f1ZY')).toBe('GSTIN 33[hidden]1ZY');
    expect(maskPanLike('Upload a clearer shop photo')).toBe('Upload a clearer shop photo');
  });

  it('masks reviewer text when it is read, wherever it is shown', () => {
    const parsed = ReviewerFeedbackSchema.parse({
      decision: 'changes_requested',
      message: 'PAN ABCZE1234F is wrong',
      fieldIssues: [{ field: 'pan', message: 'ABCZE1234F does not match the name' }],
      decidedAt: '2026-11-28T00:00:00.000Z',
    });
    expect(JSON.stringify(parsed)).not.toContain('ABCZE1234F');
  });

  it('maps fields outside the /apply steps to the review step', () => {
    expect(stepOfField('pan')).toBe('review');
  });
});
