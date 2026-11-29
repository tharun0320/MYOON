import 'package:flutter/foundation.dart';

import 'customer_tabs.dart';

/// Fail closed until real authentication is integrated. Debug inspection is
/// build configuration, never a persisted flag or an authenticated session.
String? navigationPreviewRedirect(
  String path, {
  bool isDebugBuild = kDebugMode,
}) {
  if (isDebugBuild) return null;
  final isShoppingPath =
      path == '/shopping-location' ||
      path == '/notifications' ||
      path.startsWith('/notifications/') ||
      path == '/cart' ||
      path.startsWith('/cart/') ||
      path == '/checkout' ||
      path.startsWith('/checkout/') ||
      path == '/order-confirmation' ||
      path.startsWith('/order-confirmation/') ||
      path == '/wishlist' ||
      path.startsWith('/wishlist/') ||
      path == '/store' ||
      path.startsWith('/store/') ||
      path == '/nearby-stores' ||
      path.startsWith('/nearby-stores/') ||
      path == '/nearby-products' ||
      path.startsWith('/nearby-products/') ||
      path == '/product' ||
      path.startsWith('/product/') ||
      path == '/search' ||
      path.startsWith('/search/') ||
      customerTabs.any(
        (tab) => path == tab.path || path.startsWith('${tab.path}/'),
      );
  return isShoppingPath ? '/login' : null;
}
