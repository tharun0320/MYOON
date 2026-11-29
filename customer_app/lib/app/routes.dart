import '../features/orders/presentation/screens/order_success_preview_screen.dart';
import '../features/orders/presentation/screens/delivery_map_screen.dart';
import '../features/auth/domain/auth_redirect.dart';
import '../features/cart/data/cart_repository.dart';
import '../features/auth/domain/repositories/auth_repository.dart';
import '../features/auth/presentation/providers/auth_provider.dart';
import '../features/orders/presentation/screens/order_tracking_screen.dart';
import '../features/notifications/notification_preferences.dart';
import '../features/support/help_support_screen.dart';
import '../features/location/presentation/shopping_location_screen.dart';
import '../features/settings/settings_screen.dart';

import 'package:flutter/material.dart' hide SearchController;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/presentation/screens/login_screen.dart';
import '../features/notifications/notifications_screen.dart';
import '../features/account/presentation/screens/account_screen.dart';
import '../features/account/presentation/screens/edit_profile_screen.dart';
import '../features/addresses/presentation/address_screens.dart';
import '../features/auth/presentation/screens/phone_login_screen.dart';
import '../features/auth/presentation/screens/email_login_screen.dart';
import '../features/auth/presentation/screens/reset_password_screen.dart';
import '../features/auth/presentation/screens/set_new_password_screen.dart';
import '../features/categories/presentation/providers/categories_providers.dart';
import '../features/categories/presentation/screens/categories_screen.dart';
import '../features/home/presentation/screens/home_screen.dart';
import '../features/nearby_products/presentation/nearby_products_screen.dart';
import '../features/nearby_stores/presentation/nearby_stores_screen.dart';
import '../features/search/presentation/providers/search_controller.dart';
import '../features/search/presentation/providers/store_search_controller.dart';
import '../features/search/presentation/screens/search_screen.dart';
import '../features/products/presentation/screens/product_details_screen.dart';
import '../features/products/data/fixtures/catalog_product_details_fixtures.dart';
import '../features/stores/presentation/screens/store_details_screen.dart';
import '../features/wishlist/presentation/screens/wishlist_screen.dart';
import '../features/cart/presentation/screens/cart_screen.dart';
import '../features/checkout/presentation/screens/checkout_screen.dart';
import '../features/orders/presentation/screens/order_confirmation_screen.dart';
import '../features/orders/presentation/screens/orders_screen.dart';
import '../features/orders/presentation/screens/order_details_screen.dart';
import '../features/stylist/presentation/stylist_screen.dart';
import 'navigation/customer_navigation_shell.dart';
import 'navigation/home_branch_transition.dart';
import 'navigation/navigation_access.dart';
import 'navigation/navigation_providers.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  final repository = ref.watch(authRepositoryProvider);
  final refresh = _SessionRefresh();
  final sessionSubscription = repository.authStateChanges.listen(
    (_) => refresh.changed(),
    onError: (Object _, StackTrace _) => refresh.changed(),
  );
  ref.onDispose(() {
    sessionSubscription.cancel();
    refresh.dispose();
  });
  final router = GoRouter(
    refreshListenable: refresh,
    initialLocation: CatalogProductDetailsFixtures.completePreviewEnabled
        ? '/product/${CatalogProductDetailsFixtures.completePreviewId}'
        : '/login',
    overridePlatformDefaultLocation: true,
    redirect: (context, state) {
      if (!repository.isConfigured) {
        return navigationPreviewRedirect(state.uri.path);
      }
      return authenticatedRouteRedirect(
        path: state.uri.path,
        signedIn: repository.currentUser != null,
        allowGuestCartBrowsing: CartBackendConfig.enabled,
        recovery: repository.isRecoverySession,
      );
    },
    onException: (context, state, router) => router.go('/login'),
    routes: [
      if (kDebugMode &&
          const bool.fromEnvironment('MYOON_DELIVERY_PARTNER_PREVIEW'))
        GoRoute(
          path: '/developer/delivery-partner-preview',
          builder: (_, _) => const DeliveryAssignmentPreviewScreen(),
        ),
      if (kDebugMode &&
          const bool.fromEnvironment('MYOON_DELIVERY_MAP_PREVIEW'))
        GoRoute(
          path: '/orders/:orderId/delivery-map',
          builder: (_, state) => DeliveryMapScreen(
            orderId: state.pathParameters['orderId']!,
            sample: state.uri.queryParameters['preview'] == 'sample',
            assignmentPreview:
                state.uri.queryParameters['preview'] == 'assignment',
          ),
        ),
      GoRoute(
        path: '/order-success/preview',
        builder: (context, state) => const OrderSuccessPreviewScreen(),
      ),
      GoRoute(
        path: '/orders/:orderId/tracking',
        builder: (context, state) => OrderTrackingScreen(
          orderId: state.pathParameters['orderId']!,
          previewSamples: state.uri.queryParameters['preview'] == 'sample',
        ),
      ),
      GoRoute(
        path: '/notifications/preferences',
        builder: (context, state) => const NotificationPreferencesScreen(),
      ),
      GoRoute(
        path: '/account/help',
        builder: (context, state) => const HelpSupportScreen(),
      ),
      GoRoute(
        path: '/shopping-location',
        builder: (context, state) => const ShoppingLocationScreen(),
      ),
      GoRoute(
        path: '/account/settings',
        builder: (context, state) => const SettingsScreen(),
      ),
      GoRoute(
        path: '/notifications',
        builder: (context, state) => NotificationsScreen(
          previewSamples: state.uri.queryParameters['preview'] == 'sample',
        ),
      ),
      GoRoute(
        path: '/account/addresses',
        builder: (context, state) => SavedAddressesScreen(
          selecting: state.uri.queryParameters['select'] == '1',
        ),
      ),
      GoRoute(
        path: '/account/addresses/new',
        builder: (context, state) => const AddressEditorScreen(),
      ),
      GoRoute(
        path: '/account/addresses/:id/edit',
        builder: (context, state) =>
            AddressEditorScreen(id: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/account/edit-profile',
        builder: (context, state) => const EditProfileScreen(),
      ),
      GoRoute(path: '/cart', builder: (context, state) => const CartScreen()),
      GoRoute(
        path: '/orders/:orderId',
        builder: (context, state) => OrderDetailsScreen(
          orderId: state.pathParameters['orderId']!,
          previewSamples: state.uri.queryParameters['preview'] == 'sample',
        ),
      ),
      GoRoute(
        path: '/order-confirmation/preview/:scenario',
        builder: (context, state) => OrderConfirmationPreviewScreen(
          scenario: state.pathParameters['scenario']!,
        ),
      ),
      GoRoute(
        path: '/checkout/:storeId',
        builder: (context, state) =>
            CheckoutScreen(storeId: state.pathParameters['storeId']!),
      ),
      GoRoute(
        path: '/wishlist',
        builder: (context, state) => const WishlistScreen(),
      ),
      GoRoute(
        path: '/store',
        builder: (context, state) => const StoreDetailsScreen(storeId: ''),
      ),
      GoRoute(
        path: '/store/:id',
        builder: (context, state) =>
            StoreDetailsScreen(storeId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/nearby-stores',
        builder: (context, state) => NearbyStoresScreen(
          onOpenStore: (id) =>
              context.push('/store/${Uri.encodeComponent(id)}'),
        ),
      ),
      GoRoute(
        path: '/nearby-products',
        builder: (context, state) => NearbyProductsScreen(
          onOpenProduct: (id) =>
              context.push('/product/${Uri.encodeComponent(id)}'),
        ),
      ),
      GoRoute(
        path: '/product',
        builder: (context, state) => const ProductDetailsScreen(productId: ''),
      ),
      GoRoute(
        path: '/product/:id',
        builder: (context, state) =>
            ProductDetailsScreen(productId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/search',
        builder: (context, state) {
          final screen = SearchScreen(
            onOpenProduct: (id) =>
                context.push('/product/${Uri.encodeComponent(id)}'),
            onOpenStore: (id) =>
                context.push('/store/${Uri.encodeComponent(id)}'),
            initialQuery: state.uri.queryParameters['q'],
            initialStoreId: state.uri.queryParameters['storeId'],
            // Categories hand over the stable catalog id; the name only
            // labels the filter chip. Malformed ids are ignored.
            initialCategoryId: SearchScreen.validCategoryId(
              state.uri.queryParameters['categoryId'],
            ),
            initialCategoryName: state.uri.queryParameters['categoryName'],
          );
          if (state.uri.queryParameters['from'] != 'product-tag') return screen;
          return ProviderScope(
            overrides: [
              searchControllerProvider.overrideWith(SearchController.new),
              storeSearchControllerProvider.overrideWith(
                StoreSearchController.new,
              ),
            ],
            child: screen,
          );
        },
      ),
      GoRoute(path: '/', redirect: (context, state) => '/login'),
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginScreen(),
        routes: [
          GoRoute(
            path: 'phone',
            builder: (context, state) => const PhoneLoginScreen(),
          ),
          GoRoute(
            path: 'email',
            builder: (context, state) => const EmailLoginScreen(),
          ),
          GoRoute(
            path: 'reset-password',
            builder: (context, state) => const ResetPasswordScreen(),
          ),
        ],
      ),
      GoRoute(
        path: '/set-new-password',
        builder: (context, state) => SetNewPasswordScreen(
          oobCode: state.uri.queryParameters['oobCode'] ?? '',
        ),
      ),
      StatefulShellRoute(
        navigatorContainerBuilder: (context, shell, children) =>
            HomeBranchTransition(
              currentIndex: shell.currentIndex,
              children: children,
            ),
        builder: (context, state, shell) =>
            CustomerNavigationShell(navigationShell: shell),
        branches: [
          // Other original tabs receive branches here only when implemented.
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/home',
                builder: (context, state) => Consumer(
                  builder: (context, ref, child) => PrimaryScrollController(
                    controller: ref.watch(homeScrollControllerProvider),
                    child: child!,
                  ),
                  child: HomeScreen(
                    onOpenFeature: (name) {
                      if (name == 'Notifications') {
                        context.push('/notifications');
                      } else {
                        ScaffoldMessenger.of(context)
                          ..clearSnackBars()
                          ..showSnackBar(
                            SnackBar(
                              content: Text('$name is not available yet'),
                              behavior: SnackBarBehavior.floating,
                              duration: const Duration(seconds: 2),
                            ),
                          );
                      }
                    },
                    onOpenStore: (id) =>
                        context.push('/store/${Uri.encodeComponent(id)}'),
                    onOpenProduct: (id) =>
                        context.push('/product/${Uri.encodeComponent(id)}'),
                    onOpenSearch: () => context.push('/search'),
                    onOpenNearbyProducts: () =>
                        context.push('/nearby-products'),
                    onOpenNearbyStores: () => context.push('/nearby-stores'),
                    onOpenWishlist: () => context.push('/wishlist'),
                  ),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/categories',
                builder: (context, state) => Consumer(
                  builder: (context, ref, child) => PrimaryScrollController(
                    controller: ref.watch(categoriesScrollControllerProvider),
                    child: child!,
                  ),
                  child: CategoriesScreen(
                    onCartTap: () => context.push('/cart'),
                    onCategoryTap: (category) =>
                        context.push(CategoriesScreen.searchLocation(category)),
                  ),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/stylist',
                builder: (context, state) => StylistScreen(
                  onOpenProduct: (id) =>
                      context.push('/product/${Uri.encodeComponent(id)}'),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/orders',
                builder: (context, state) => OrdersScreen(
                  previewSamples:
                      state.uri.queryParameters['preview'] == 'sample',
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/account',
                builder: (context, state) => const AccountScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

class _SessionRefresh extends ChangeNotifier {
  void changed() => notifyListeners();
}
