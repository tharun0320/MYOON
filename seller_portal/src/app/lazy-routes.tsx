import { lazy } from 'react';

export const SignInPage = lazy(() =>
  import('../features/auth/presentation/SignInPage').then((m) => ({ default: m.SignInPage })),
);
export const RegisterPage = lazy(() =>
  import('../features/auth/presentation/RegisterPage').then((m) => ({ default: m.RegisterPage })),
);
export const BusinessTaxPage = lazy(() =>
  import('../features/onboarding/presentation/BusinessTaxPage').then((m) => ({ default: m.BusinessTaxPage })),
);
export const StoreSetupPage = lazy(() =>
  import('../features/onboarding/presentation/StoreSetupPage').then((m) => ({ default: m.StoreSetupPage })),
);
export const LocationHoursPage = lazy(() =>
  import('../features/onboarding/presentation/LocationHoursPage').then((m) => ({ default: m.LocationHoursPage })),
);
export const GettingStartedPage = lazy(() =>
  import('../features/onboarding/presentation/GettingStartedPage').then((m) => ({ default: m.GettingStartedPage })),
);
export const ReviewPage = lazy(() => import('../features/onboarding/presentation/ReviewPage').then((m) => ({ default: m.ReviewPage })));
export const BankPayoutsPage = lazy(() =>
  import('../features/onboarding/presentation/BankPayoutsPage').then((m) => ({ default: m.BankPayoutsPage })),
);
export const ApplyPage = lazy(() =>
  import('../features/onboarding/presentation/ApplyPage').then((m) => ({ default: m.ApplyPage })),
);
export const ApplicationStatusPage = lazy(() =>
  import('../features/onboarding/presentation/ApplicationStatusPage').then((m) => ({ default: m.ApplicationStatusPage })),
);
export const SelectStorePage = lazy(() =>
  import('../features/stores/presentation/SelectStorePage').then((m) => ({ default: m.SelectStorePage })),
);
export const DashboardPage = lazy(() =>
  import('../features/dashboard/presentation/DashboardPage').then((m) => ({ default: m.DashboardPage })),
);
export const ProductListPage = lazy(() =>
  import('../features/products/presentation/ProductListPage').then((m) => ({ default: m.ProductListPage })),
);
export const NewProductPage = lazy(() =>
  import('../features/products/presentation/ProductEditorPage').then((m) => ({ default: m.NewProductPage })),
);
export const ProductDetailPage = lazy(() =>
  import('../features/products/presentation/ProductDetailPage').then((m) => ({ default: m.ProductDetailPage })),
);
export const EditProductPage = lazy(() =>
  import('../features/products/presentation/ProductEditorPage').then((m) => ({ default: m.EditProductPage })),
);
export const InventoryListPage = lazy(() =>
  import('../features/inventory/presentation/InventoryListPage').then((m) => ({ default: m.InventoryListPage })),
);
export const OrderListPage = lazy(() =>
  import('../features/orders/presentation/OrderListPage').then((m) => ({ default: m.OrderListPage })),
);
export const OrderDetailPage = lazy(() =>
  import('../features/orders/presentation/OrderDetailPage').then((m) => ({ default: m.OrderDetailPage })),
);
export const PaymentsPage = lazy(() =>
  import('../features/payments/presentation/PaymentsPage').then((m) => ({ default: m.PaymentsPage })),
);
export const AnalyticsPage = lazy(() =>
  import('../features/analytics/presentation/AnalyticsPage').then((m) => ({ default: m.AnalyticsPage })),
);
export const SupportPage = lazy(() =>
  import('../features/support/presentation/SupportPage').then((m) => ({ default: m.SupportPage })),
);
export const NewSupportTicketPage = lazy(() =>
  import('../features/support/presentation/NewSupportTicketPage').then((m) => ({ default: m.NewSupportTicketPage })),
);
export const SupportTicketPage = lazy(() =>
  import('../features/support/presentation/SupportTicketPage').then((m) => ({ default: m.SupportTicketPage })),
);
export const SettlementDetailPage = lazy(() =>
  import('../features/payments/presentation/SettlementDetailPage').then((m) => ({ default: m.SettlementDetailPage })),
);
export const StoreSettingsPage = lazy(() =>
  import('../features/store/presentation/StoreSettingsPage').then((m) => ({ default: m.StoreSettingsPage })),
);
export const TeamPage = lazy(() =>
  import('../features/team/presentation/TeamPage').then((m) => ({ default: m.TeamPage })),
);
export const AcceptInvitePage = lazy(() =>
  import('../features/team/presentation/AcceptInvitePage').then((m) => ({ default: m.AcceptInvitePage })),
);
