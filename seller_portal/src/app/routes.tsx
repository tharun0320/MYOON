import { Suspense, type ReactNode } from 'react';
import type { RouteObject } from 'react-router';
import { AnalyticsRoute } from '../features/analytics/AnalyticsRoute';
import { SupportRoute } from '../features/support/SupportRoute';
import { LoadingState } from '../shared/ui/States';
import { RequireSession } from './guards/RequireSession';
import { StoreScope } from './guards/StoreScope';
import type { ShellHeading } from './layout/AppShell';
import {
  AcceptInvitePage,
  AnalyticsPage,
  ApplicationStatusPage,
  ApplyPage,
  BankPayoutsPage,
  BusinessTaxPage,
  DashboardPage,
  EditProductPage,
  GettingStartedPage,
  InventoryListPage,
  LocationHoursPage,
  NewSupportTicketPage,
  NewProductPage,
  OrderDetailPage,
  OrderListPage,
  PaymentsPage,
  ProductDetailPage,
  ProductListPage,
  RegisterPage,
  ReviewPage,
  SelectStorePage,
  SettlementDetailPage,
  SignInPage,
  StoreSettingsPage,
  StoreSetupPage,
  SupportPage,
  SupportTicketPage,
  TeamPage,
} from './lazy-routes';
import { NotFoundPage } from './NotFoundPage';
import { RootRedirect } from './RootRedirect';
import { RouteErrorPage } from './RouteErrorPage';

function suspense(element: ReactNode) {
  return <Suspense fallback={<LoadingState lines={4} />}>{element}</Suspense>;
}

export const routes: RouteObject[] = [
  {
    errorElement: <RouteErrorPage />,
    children: [
      { path: '/', element: <RootRedirect /> },
      { path: '/sign-in', element: suspense(<SignInPage />) },
      { path: '/register', element: suspense(<RegisterPage />) },
      {
        element: <RequireSession />,
        children: [
          { path: '/apply', element: suspense(<ApplyPage />) },
          { path: '/apply/status', element: suspense(<ApplicationStatusPage />) },
          // Screen 2 of the seven-screen onboarding. /apply stays until all seven are approved.
          { path: '/onboarding/business', element: suspense(<BusinessTaxPage />) },
          // Screen 3. Its Save goes on to /apply until Screen 4 exists.
          { path: '/onboarding/store', element: suspense(<StoreSetupPage />) },
          // Screen 4. Its Save goes on to /apply until Screen 5 exists.
          { path: '/onboarding/location', element: suspense(<LocationHoursPage />) },
          // Screen 5. Its Save goes on to Screen 6.
          { path: '/onboarding/bank', element: suspense(<BankPayoutsPage />) },
          // Screen 6: review only. It never submits; /apply keeps the working submission.
          { path: '/onboarding/review', element: suspense(<ReviewPage />) },
          // Screen 7: the application's status, read-only. /apply/status stays for the /apply flow.
          { path: '/onboarding/status', element: suspense(<GettingStartedPage />) },
          { path: '/select-store', element: suspense(<SelectStorePage />) },
          { path: '/accept-invite', element: suspense(<AcceptInvitePage />) },
          {
            path: '/s/:storeId',
            element: <StoreScope />,
            children: [
              { index: true, element: suspense(<DashboardPage />), handle: { shellTitle: 'Store overview' } satisfies ShellHeading },
              {
                path: 'products',
                element: suspense(<ProductListPage />),
                handle: {
                  shellTitle: 'Products',
                  shellSubtitle: 'Catalog and review status for {store}.',
                } satisfies ShellHeading,
              },
              { path: 'products/new', element: suspense(<NewProductPage />) },
              { path: 'products/:productId', element: suspense(<ProductDetailPage />) },
              { path: 'products/:productId/edit', element: suspense(<EditProductPage />) },
              { path: 'inventory', element: suspense(<InventoryListPage />) },
              {
                path: 'orders',
                element: suspense(<OrderListPage />),
                handle: {
                  shellTitle: 'Orders',
                  shellSubtitle: 'Manage and fulfil orders for {store}.',
                } satisfies ShellHeading,
              },
              { path: 'orders/:orderId', element: suspense(<OrderDetailPage />) },
              { path: 'payments', element: suspense(<PaymentsPage />) },
              { path: 'payments/settlements/:settlementId', element: suspense(<SettlementDetailPage />) },
              { path: 'analytics', element: <AnalyticsRoute />, children: [{ index: true, element: suspense(<AnalyticsPage />) }] },
              { path: 'store/:section?', element: suspense(<StoreSettingsPage />) },
              { path: 'team', element: suspense(<TeamPage />) },
              {
                path: 'support',
                element: <SupportRoute />,
                children: [
                  { index: true, element: suspense(<SupportPage />) },
                  { path: 'new', element: suspense(<NewSupportTicketPage />) },
                  { path: ':ticketId', element: suspense(<SupportTicketPage />) },
                ],
              },
            ],
          },
        ],
      },
      { path: '*', element: <NotFoundPage /> },
    ],
  },
];
