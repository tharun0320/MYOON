import { describe, expect, it } from 'vitest';
import { PaiseSchema, PositivePaiseSchema, addPaise, formatPaise, paise } from '../src';

describe('money in integer paise', () => {
  it('accepts integers and rejects fractional or unsafe values', () => {
    expect(PaiseSchema.safeParse(129900).success).toBe(true);
    expect(PaiseSchema.safeParse(1299.5).success).toBe(false);
    expect(PaiseSchema.safeParse(Number.MAX_SAFE_INTEGER + 2).success).toBe(false);
    expect(PaiseSchema.safeParse('129900').success).toBe(false);
  });

  it('requires positive prices where the schema does', () => {
    expect(PositivePaiseSchema.safeParse(0).success).toBe(false);
    expect(PositivePaiseSchema.safeParse(-100).success).toBe(false);
    expect(PositivePaiseSchema.safeParse(1).success).toBe(true);
  });

  it('adds without floating point drift', () => {
    expect(addPaise(paise(10), paise(20))).toBe(30);
  });

  it('formats in Indian grouping', () => {
    expect(formatPaise(paise(12345678))).toBe('₹1,23,456.78');
    expect(formatPaise(paise(129900), { whole: true })).toBe('₹1,299');
    expect(formatPaise(paise(129950), { whole: true })).toBe('₹1,299.50');
  });
});
