import type { IconName } from '../../../shared/ui/Icon';

type HelpDestination = '' | 'orders' | 'products' | 'inventory' | 'payments' | 'store' | 'team';

export const HELP_CATEGORIES = {
  gettingStarted: { label: 'Getting started', icon: 'home' },
  orders: { label: 'Orders and fulfilment', icon: 'orders' },
  products: { label: 'Products and catalog', icon: 'products' },
  inventory: { label: 'Inventory and pricing', icon: 'inventory' },
  exceptional: { label: 'Exceptional order complaints', icon: 'alert' },
  payments: { label: 'Payments and settlements', icon: 'rupee' },
  account: { label: 'Account and store', icon: 'store' },
  team: { label: 'Team and permissions', icon: 'team' },
  technical: { label: 'Technical assistance', icon: 'info' },
} as const satisfies Record<string, { label: string; icon: IconName }>;
export type HelpCategory = keyof typeof HELP_CATEGORIES;

export interface HelpArticle {
  id: string;
  category: HelpCategory;
  question: string;
  answer: string;
  keywords?: string;
  link?: { to: HelpDestination; label: string };
}

export const HELP_ARTICLES: readonly HelpArticle[] = [
  {
    id: 'getting-started', category: 'gettingStarted', question: 'Where should I start in the Seller Portal?',
    answer: 'Choose a store from your store list, or use the store selector to switch between stores you can access. Open Store overview to see the available sections and the current store’s activity.',
    keywords: 'get started getting started store picker select switch overview dashboard',
    link: { to: '', label: 'Open store overview' },
  },
  {
    id: 'order-reference', category: 'orders', question: 'Where can I find an order reference?',
    answer: 'Open an order from the Orders list to see its reference, fulfilment status and recorded activity. Eligible roles can review a cancellation request from the order detail when one is present.',
    keywords: 'order number order ID shipping fulfilment cancellation',
    link: { to: 'orders', label: 'Open orders' },
  },
  {
    id: 'product-review', category: 'products', question: 'Where can I see a product’s review status?',
    answer: 'Open the product in Products to see its review status and any recorded feedback. Inventory shows stock by variant. The actions available in each section depend on your role and store status.',
    keywords: 'catalogue catalog moderation listing variants quantity',
    link: { to: 'products', label: 'Open products' },
  },
  {
    id: 'inventory-stock', category: 'inventory', question: 'How can I check stock or pricing for a variant?',
    answer: 'Use Inventory to find the product and its variants. Each row shows recorded stock, or that stock has yet to be entered. Stock adjustments and changes to offer pricing depend on your role and store status.',
    keywords: 'stock inventory size colour quantity price pricing offer',
    link: { to: 'inventory', label: 'Open inventory' },
  },
  {
    id: 'complaint', category: 'exceptional', question: 'What can I record in an exceptional order complaint?',
    answer: 'In the fixture preview, an eligible Owner or Manager can describe an exceptional product issue and link it to an order. Include the affected item if the order has multiple items. Complaint tickets record evidence and outcomes for review. Regular returns and exchanges are outside this workflow, and a ticket grants no remedy.',
    keywords: 'damage damaged defect defective wrong incorrect missing counterfeit not as described misrepresented return refund replacement evidence',
  },
  {
    id: 'payments', category: 'payments', question: 'Where can I review payments and settlements?',
    answer: 'Payments and settlements is restricted to Owners of approved or suspended stores. The fixture preview shows synthetic transaction and settlement history, which the Owner can read during suspension. Finance tickets in this preview require an approved store. Settlement schedules and fees are pending policy decisions.',
    keywords: 'finance payout transaction ledger dispute history',
    link: { to: 'payments', label: 'Open payments and settlements' },
  },
  {
    id: 'store-status', category: 'account', question: 'Where can I check my store’s status?',
    answer: 'Store settings shows your store’s recorded status and profile information. Eligible Owners in the fixture preview can create a private account or store lifecycle request, including when a store is awaiting approval or suspended.',
    keywords: 'lifecycle pending draft approval suspension profile sign-in account',
    link: { to: 'store', label: 'Open store settings' },
  },
  {
    id: 'team', category: 'team', question: 'Where can I see team roles and permissions?',
    answer: 'Team shows roster information to authorized roles. Store Owners with team management access can manage eligible invitations and memberships from that section. Store status can restrict changes.',
    keywords: 'staff manager owner invite access users member',
    link: { to: 'team', label: 'Open team' },
  },
  {
    id: 'technical', category: 'technical', question: 'What should I include when something fails to load?',
    answer: 'Describe the page, the action you took, the resulting message and whether the issue happens again. For fixture tickets, use synthetic information only and leave out passwords, payment details and personal information.',
    keywords: 'technical problem broken page error retry',
  },
];

export const POPULAR_HELP = [
  { articleId: 'order-reference', label: 'Find an order reference' },
  { articleId: 'product-review', label: 'Check product review status' },
  { articleId: 'store-status', label: 'Check store status' },
] as const;
