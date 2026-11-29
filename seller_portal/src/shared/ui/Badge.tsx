import type { ReactNode } from 'react';

export type BadgeTone = 'brand' | 'ok' | 'warn' | 'danger' | 'muted';

export function Badge({ tone = 'brand', children }: { tone?: BadgeTone; children: ReactNode }) {
  return <span className={tone === 'brand' ? 'badge' : `badge badge--${tone}`}>{children}</span>;
}
