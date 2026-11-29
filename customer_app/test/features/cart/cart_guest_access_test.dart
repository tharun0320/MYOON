import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/features/auth/domain/auth_redirect.dart';

void main() {
  test('approved Cart gate allows only public discovery and guest cart', () {
    for (final path in [
      '/home',
      '/categories',
      '/search',
      '/cart',
      '/product/p',
      '/store/s',
    ]) {
      expect(
        authenticatedRouteRedirect(
          path: path,
          signedIn: false,
          recovery: false,
          allowGuestCartBrowsing: true,
        ),
        isNull,
      );
      expect(
        authenticatedRouteRedirect(
          path: path,
          signedIn: false,
          recovery: false,
        ),
        '/login',
      );
    }
    for (final path in [
      '/account',
      '/orders',
      '/wishlist',
      '/checkout/s',
      '/account/addresses',
      '/cart/private',
    ]) {
      expect(
        authenticatedRouteRedirect(
          path: path,
          signedIn: false,
          recovery: false,
          allowGuestCartBrowsing: true,
        ),
        '/login',
      );
    }
  });
  test('Cart guest gate preserves recovery and signed-in redirect', () {
    expect(
      authenticatedRouteRedirect(
        path: '/cart',
        signedIn: true,
        recovery: true,
        allowGuestCartBrowsing: true,
      ),
      '/set-new-password',
    );
    expect(
      authenticatedRouteRedirect(
        path: '/login',
        signedIn: true,
        recovery: false,
        allowGuestCartBrowsing: true,
      ),
      '/home',
    );
  });
}
