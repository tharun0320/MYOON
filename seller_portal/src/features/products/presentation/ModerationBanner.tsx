import type { SellerProductDetail } from '@myoon/contracts';
import { formatDate } from '../../../shared/lib/format';
import { ButtonLink } from '../../../shared/ui/Button';
import { Icon, type IconName } from '../../../shared/ui/Icon';
import { EmptyState } from '../../../shared/ui/States';
import { MODERATION_EXPLANATION, MODERATION_LABELS } from './product-labels';

const ICONS: Record<SellerProductDetail['moderation']['status'], IconName> = {
  draft: 'info',
  pending_review: 'clock',
  approved: 'check',
  rejected: 'alert',
  suspended: 'lock',
};

/** Moderation state with the seller-visible review note, when there is one. */
export function ModerationBanner({
  product,
  editPath,
}: {
  product: SellerProductDetail;
  /** Optional link base for quick-jumping to relevant editable sections on rejected items. */
  editPath?: string | undefined;
}) {
  const { status, note, reviewedAt, submittedAt } = product.moderation;
  const tone = status === 'rejected' || status === 'suspended' ? 'moderation--alert' : status === 'approved' ? 'moderation--ok' : '';
  return (
    <section className={`moderation ${tone}`} aria-label="Review status">
      <Icon name={ICONS[status]} size={20} />
      <div className="moderation__body">
        <p className="moderation__title">{MODERATION_LABELS[status]}</p>
        <p>{MODERATION_EXPLANATION[status]}</p>
        {note !== null ? (
          <div className="moderation__note">
            <p className="moderation__note-label">Note from the MYOON review{reviewedAt !== null ? `, ${formatDate(reviewedAt)}` : ''}</p>
            <p>{note}</p>
            {status === 'rejected' && editPath !== undefined ? (
              <div className="moderation__jumps" aria-label="Jump to product sections to fix">
                <span>Fix in editor:</span>
                <ButtonLink to={`${editPath}#section-basics`} variant="ghost" size="sm">
                  Basic info
                </ButtonLink>
                <ButtonLink to={`${editPath}#section-images`} variant="ghost" size="sm">
                  Photos
                </ButtonLink>
                <ButtonLink to={`${editPath}#section-variants`} variant="ghost" size="sm">
                  Variants
                </ButtonLink>
                <ButtonLink to={`${editPath}#section-tax`} variant="ghost" size="sm">
                  Pricing &amp; HSN
                </ButtonLink>
              </div>
            ) : null}
          </div>
        ) : null}
        {status === 'pending_review' && submittedAt !== null ? <p className="muted">Submitted {formatDate(submittedAt)}</p> : null}
      </div>
    </section>
  );
}

export function ProductNotFound({ productsPath }: { productsPath: string }) {
  return (
    <EmptyState
      icon="products"
      title="This product is not available in this store"
      detail={<p>It may have been removed, or it belongs to another store.</p>}
      actions={
        <ButtonLink to={productsPath} variant="secondary">
          Back to products
        </ButtonLink>
      }
    />
  );
}
