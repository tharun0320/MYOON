import { SELLER_RPC_CATALOG, type RpcStage, type SellerCapability, type SellerRpcName } from '@myoon/contracts';
import { useActiveStore } from './stores/active-store';
import { Badge, type BadgeTone } from '../shared/ui/Badge';
import { PageHeader } from '../shared/ui/PageHeader';
import { Panel } from '../shared/ui/Panel';
import { PermissionDeniedState } from '../shared/ui/States';

const STAGE_COPY: Record<RpcStage, { label: string; tone: BadgeTone }> = {
  hosted_dev: { label: 'Hosted (dev)', tone: 'ok' },
  local_proposal_on_hold: { label: 'Written, not deployed', tone: 'warn' },
  proposed_s0: { label: 'Proposed only', tone: 'muted' },
};

interface FeaturePlaceholderProps {
  title: string;
  lede: string;
  /** Rendering hint. Without it the page shows the permission-denied state. */
  requires?: SellerCapability;
  deniedWhat: string;
  planned: readonly string[];
  contracts: readonly SellerRpcName[];
}

/**
 * Route placeholder for S1B screens. Lists what is planned and, honestly, which
 * server contracts it depends on and whether they exist yet.
 */
export function FeaturePlaceholder({ title, lede, requires, deniedWhat, planned, contracts }: FeaturePlaceholderProps) {
  const { can, basePath } = useActiveStore();
  if (requires !== undefined && !can(requires)) {
    return (
      <>
        <PageHeader title={title} />
        <Panel>
          <PermissionDeniedState what={deniedWhat} storePath={basePath} />
        </Panel>
      </>
    );
  }
  const rows = SELLER_RPC_CATALOG.filter((entry) => (contracts as readonly string[]).includes(entry.name));
  return (
    <>
      <PageHeader title={title} lede={lede} />
      <div className="placeholder-grid">
        <Panel title="Coming in the next stage">
          <ul className="plain-list">
            {planned.map((item) => (
              <li key={item}>{item}</li>
            ))}
          </ul>
        </Panel>
        <Panel title="Server contracts this screen needs">
          <ul className="contract-list">
            {rows.map((entry) => (
              <li key={entry.name}>
                <code>{entry.name}</code>
                <Badge tone={STAGE_COPY[entry.stage].tone}>{STAGE_COPY[entry.stage].label}</Badge>
                <span className="contract-list__purpose">
                  {entry.purpose}. {entry.source}.
                </span>
              </li>
            ))}
          </ul>
        </Panel>
      </div>
    </>
  );
}
