/**
 * Where each RPC named by the seller portal stands today.
 *
 * - `hosted_dev`: applied to the hosted development project (migrations 001–006, 008–010).
 * - `local_proposal_on_hold`: written in `customer_app/supabase/proposals/011–023`, verified
 *   locally only. Part of `orders_stage3_v1`, which is ON HOLD until hosted PostgREST is 16.x.
 *   None of these exist on hosted Supabase.
 * - `proposed_s0`: named in the S0 architecture report (Proposals 024–030). No SQL has been
 *   written. The name may still change.
 *
 * Nothing in this file calls an RPC. It exists so the UI and reviewers can see, in one
 * place, which server contracts are real and which are design intentions.
 */
export const RPC_STAGES = ['hosted_dev', 'local_proposal_on_hold', 'proposed_s0'] as const;
export type RpcStage = (typeof RPC_STAGES)[number];

export interface RpcCatalogEntry {
  readonly name: string;
  readonly stage: RpcStage;
  /** Proposal or migration that defines (or would define) it. */
  readonly source: string;
  readonly purpose: string;
}

export const SELLER_RPC_CATALOG = [
  // Written in local proposals (not hosted)
  { name: 'order_details', stage: 'local_proposal_on_hold', source: 'Proposal 012', purpose: 'Order detail; staff pass the read policy. Not used by the seller portal: it returns recipient contact data' },
  { name: 'order_seller_advance_status', stage: 'local_proposal_on_hold', source: 'Proposal 014', purpose: 'Advance an order to a target status' },
  { name: 'order_confirm', stage: 'local_proposal_on_hold', source: 'Proposal 014', purpose: 'placed → confirmed' },
  { name: 'order_pack', stage: 'local_proposal_on_hold', source: 'Proposal 014', purpose: 'confirmed → packing' },
  { name: 'order_ready_for_delivery', stage: 'local_proposal_on_hold', source: 'Proposal 014', purpose: 'packing → ready_for_delivery' },
  { name: 'order_cancel_by_seller', stage: 'local_proposal_on_hold', source: 'Proposal 013', purpose: 'Seller cancels with a reason' },
  { name: 'order_cancellation_review', stage: 'local_proposal_on_hold', source: 'Proposal 013', purpose: 'Approve or reject a customer cancellation request' },
  { name: 'order_acknowledge_handover', stage: 'local_proposal_on_hold', source: 'Proposal 018', purpose: 'Boutique acknowledges rider handover' },
  { name: 'order_dispatch_create_wave', stage: 'local_proposal_on_hold', source: 'Proposal 018', purpose: 'Create a dispatch wave' },

  // Proposed in S0 only (no SQL exists)
  { name: 'seller_context', stage: 'proposed_s0', source: 'Proposal 025 (proposed)', purpose: 'Memberships, roles, store statuses, latest application' },
  { name: 'seller_application_save', stage: 'proposed_s0', source: 'Proposal 025 (proposed)', purpose: 'Create or update the caller’s draft or changes-requested application' },
  { name: 'seller_application_submit', stage: 'proposed_s0', source: 'Proposal 025 (proposed)', purpose: 'Submit an application for review' },
  { name: 'seller_application_get', stage: 'proposed_s0', source: 'Proposal 025 (proposed)', purpose: 'The caller’s latest application with reviewer feedback and history' },
  { name: 'seller_application_withdraw', stage: 'proposed_s0', source: 'Proposal 025 (proposed)', purpose: 'Withdraw the caller’s live application' },
  { name: 'seller_staff_list', stage: 'proposed_s0', source: 'Proposal 025 (proposed)', purpose: 'List store team, invitations and team audit entries' },
  { name: 'seller_staff_invite', stage: 'proposed_s0', source: 'Proposal 025 (proposed)', purpose: 'Invite a manager or staff member with a hashed single-use expiring token' },
  { name: 'seller_staff_invite_revoke', stage: 'proposed_s0', source: 'Proposal 025 (proposed)', purpose: 'Revoke a pending team invitation' },
  { name: 'seller_staff_accept_invite', stage: 'proposed_s0', source: 'Proposal 025 (proposed)', purpose: 'Accept a store team invitation bound to store and invitee email' },
  { name: 'seller_staff_set_role', stage: 'proposed_s0', source: 'Proposal 025 (proposed)', purpose: 'Change a permitted team member role between manager and staff' },
  { name: 'seller_staff_remove', stage: 'proposed_s0', source: 'Proposal 025 (proposed)', purpose: 'Revoke a permitted team member store access' },
  { name: 'seller_store_get', stage: 'proposed_s0', source: 'Proposal 026 (proposed)', purpose: 'Store profile, hours, delivery and tax summary' },
  { name: 'seller_store_profile_update', stage: 'proposed_s0', source: 'Proposal 026 (proposed)', purpose: 'Update boutique profile, description, address and contact details' },
  { name: 'seller_store_hours_replace', stage: 'proposed_s0', source: 'Proposal 026 (proposed)', purpose: 'Replace weekly operating schedule' },
  { name: 'seller_store_hour_exception_set', stage: 'proposed_s0', source: 'Proposal 026 (proposed)', purpose: 'Set date-specific closure or special hours' },
  { name: 'seller_store_hour_exception_delete', stage: 'proposed_s0', source: 'Proposal 026 (proposed)', purpose: 'Delete date-specific closure exception' },
  { name: 'seller_products_list', stage: 'proposed_s0', source: 'Proposal 027 (proposed)', purpose: 'Store catalog list with search, filters and pages' },
  { name: 'seller_product_get', stage: 'proposed_s0', source: 'Proposal 027 (proposed)', purpose: 'One product of the store, with moderation and change request' },
  { name: 'seller_product_create_draft', stage: 'proposed_s0', source: 'Proposal 027 (proposed)', purpose: 'Create a draft product and an unlisted offer' },
  { name: 'seller_product_update_draft', stage: 'proposed_s0', source: 'Proposal 027 (proposed)', purpose: 'Save a draft or rejected product (compare-and-set revision)' },
  { name: 'seller_variant_upsert', stage: 'proposed_s0', source: 'Proposal 027 (proposed)', purpose: 'Add or change a size or colour on a draft' },
  { name: 'seller_variant_remove', stage: 'proposed_s0', source: 'Proposal 027 (proposed)', purpose: 'Remove a size or colour from a draft' },
  { name: 'seller_product_submit', stage: 'proposed_s0', source: 'Proposal 027 (proposed)', purpose: 'Send a draft for MYOON review' },
  { name: 'seller_product_change_request_create', stage: 'proposed_s0', source: 'Proposal 027 (proposed)', purpose: 'Propose edits to a live product' },
  { name: 'seller_product_change_request_cancel', stage: 'proposed_s0', source: 'Proposal 027 (proposed)', purpose: 'Withdraw a pending change request' },
  { name: 'seller_offer_set_price', stage: 'proposed_s0', source: 'Proposal 027 (proposed)', purpose: 'Change the store price within a server bound' },
  { name: 'seller_offer_set_active', stage: 'proposed_s0', source: 'Proposal 027 (proposed)', purpose: 'List or unlist the store offer' },
  { name: 'seller_media_register_upload', stage: 'proposed_s0', source: 'Proposal 028 (proposed)', purpose: 'Register an uploaded image for server verification' },
  { name: 'seller_categories_list', stage: 'proposed_s0', source: 'Reads public.categories (read path open)', purpose: 'Category choices for the editor' },
  { name: 'seller_inventory_list', stage: 'proposed_s0', source: 'Proposal 027 (proposed)', purpose: 'Store inventory list with search, stock filters and sorting' },
  { name: 'seller_inventory_history_list', stage: 'proposed_s0', source: 'Proposal 027 (proposed)', purpose: 'Audit trail of stock adjustments per variant' },
  { name: 'seller_stock_set', stage: 'proposed_s0', source: 'Proposal 027 (proposed)', purpose: 'Compare-and-set stock' },
  { name: 'seller_stock_adjust', stage: 'proposed_s0', source: 'Proposal 027 (proposed)', purpose: 'Signed stock delta with reason' },
  { name: 'seller_orders_list', stage: 'proposed_s0', source: 'Proposal 029 (proposed)', purpose: 'Seller order queue with keyset pagination' },
  { name: 'seller_order_details', stage: 'proposed_s0', source: 'Proposal 029 (proposed)', purpose: 'Seller order detail without recipient contact data, with available actions' },
  { name: 'seller_dashboard_summary', stage: 'proposed_s0', source: 'Proposal 029 (proposed)', purpose: 'Server-computed dashboard figures' },
] as const satisfies readonly RpcCatalogEntry[];

export type SellerRpcName = (typeof SELLER_RPC_CATALOG)[number]['name'];

export function rpcStage(name: SellerRpcName): RpcStage {
  const entry = SELLER_RPC_CATALOG.find((candidate) => candidate.name === name);
  if (entry === undefined) throw new Error(`Unknown RPC ${name}`);
  return entry.stage;
}

/**
 * Business statuses returned in the JSON body of the Proposal 014 seller
 * fulfilment RPCs (`status` key).
 */
export const SELLER_ADVANCE_RESULT_STATUSES = ['SUCCESS', 'ALREADY_IN_TARGET_STATUS'] as const;
export type SellerAdvanceResultStatus = (typeof SELLER_ADVANCE_RESULT_STATUSES)[number];
