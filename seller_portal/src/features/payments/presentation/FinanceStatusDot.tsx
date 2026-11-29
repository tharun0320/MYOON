import type { FinanceDotTone } from './payments-labels';

const DOT_CLASS: Readonly<Record<FinanceDotTone, string>> = {
  amber: 'pay-dot pay-dot--amber',
  purple: 'pay-dot pay-dot--purple',
  turquoise: 'pay-dot pay-dot--turquoise',
  teal: 'pay-dot pay-dot--teal',
  red: 'pay-dot pay-dot--red',
  grey: 'pay-dot pay-dot--grey',
};

const STATUS_CLASS: Readonly<Record<FinanceDotTone, string>> = {
  amber: 'pay-status pay-status--amber',
  purple: 'pay-status pay-status--purple',
  turquoise: 'pay-status pay-status--turquoise',
  teal: 'pay-status pay-status--teal',
  red: 'pay-status pay-status--red',
  grey: 'pay-status pay-status--grey',
};

export function FinanceStatusDot({ tone, label }: { tone: FinanceDotTone; label: string }) {
  return (
    <span className={STATUS_CLASS[tone]}>
      <span className={DOT_CLASS[tone]} aria-hidden="true" />
      <span>{label}</span>
    </span>
  );
}
