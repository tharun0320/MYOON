import { useState } from 'react';
import { useQueryClient } from '@tanstack/react-query';
import { FIXTURE_SCENARIOS, useRepositories, type FixtureScenario } from '../repositories';
import { Icon } from '../../shared/ui/Icon';

const DATA_QUERY_ROOTS = new Set(['dashboard', 'products', 'inventory', 'orders', 'store', 'team', 'application']);
const ANALYTICS_QUERIES = { queryKey: ['analytics'] } as const;
const SUPPORT_QUERIES = { queryKey: ['support'] } as const;

const SCENARIO_LABELS: Record<FixtureScenario, string> = {
  ready: 'Normal data',
  empty: 'Empty store',
  error: 'Network error',
  slow: 'Slow network',
};

/**
 * Always visible in fixture mode, on every page, so synthetic data is never
 * mistaken for a live store. Includes the developer data-state switch.
 */
export function FixtureBanner() {
  const { fixtureControls, mode } = useRepositories();
  const queryClient = useQueryClient();
  const [scenario, setScenario] = useState<FixtureScenario>(() => fixtureControls?.getScenario() ?? 'ready');

  if (import.meta.env.PROD && import.meta.env.MODE !== 'fixtures') return null;
  if (mode !== 'fixtures' || fixtureControls === null) return null;

  return (
    <div className="fixture-banner" role="region" aria-label="Fixture preview notice" data-testid="fixture-banner">
      <Icon name="flask" size={18} />
      <p>
        <span className="fixture-banner__label">Fixture preview.</span> Synthetic stores and orders. Not connected to MYOON servers;
        nothing here is saved.
      </p>
      <div className="fixture-banner__controls">
        <label htmlFor="fixture-scenario">Data state</label>
        <select
          id="fixture-scenario"
          className="fixture-banner__select"
          value={scenario}
          onChange={(event) => {
            const next = event.target.value as FixtureScenario;
            fixtureControls.setScenario(next);
            setScenario(next);
            // Refresh every data query (not the session or store memberships) so the new state shows at once.
            void queryClient.invalidateQueries({ predicate: (query) => DATA_QUERY_ROOTS.has(String(query.queryKey[0])) });
            // A first load can otherwise reuse the request started under the earlier fixture scenario.
            void queryClient.cancelQueries(ANALYTICS_QUERIES).then(() => queryClient.invalidateQueries(ANALYTICS_QUERIES));
            void queryClient.cancelQueries(SUPPORT_QUERIES).then(() => queryClient.invalidateQueries(SUPPORT_QUERIES));
          }}
        >
          {FIXTURE_SCENARIOS.map((value) => (
            <option key={value} value={value}>
              {SCENARIO_LABELS[value]}
            </option>
          ))}
        </select>
      </div>
    </div>
  );
}
