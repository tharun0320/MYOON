/// No external redirects and no debug bypass when using real authentication.
String? authenticatedRouteRedirect({
  required String path,
  required bool signedIn,
  required bool recovery,
  bool allowGuestCartBrowsing = false,
}) {
  if (recovery && signedIn) {
    return path == '/set-new-password' ? null : '/set-new-password';
  }
  final authPage = path == '/login' || path.startsWith('/login/');
  if (!signedIn) {
    final publicCartPath =
        const {
          '/home',
          '/categories',
          '/search',
          '/cart',
          '/nearby-products',
          '/nearby-stores',
          '/product',
          '/store',
        }.contains(path) ||
        path.startsWith('/product/') ||
        path.startsWith('/store/');
    return authPage || (allowGuestCartBrowsing && publicCartPath)
        ? null
        : '/login';
  }
  if (authPage || path == '/' || path == '/set-new-password') return '/home';
  return null;
}
