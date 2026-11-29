import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:wearnow_customer/app/app.dart';
import 'package:wearnow_customer/app/routes.dart';
import 'package:wearnow_customer/features/auth/presentation/screens/login_screen.dart';
import 'package:wearnow_customer/features/home/data/repositories/home_repository.dart';
import 'package:wearnow_customer/features/home/data/repositories/supabase_home_repository.dart';
import 'package:wearnow_customer/features/home/presentation/screens/home_screen.dart';
import 'package:wearnow_customer/main.dart' as entry;

// Guest checks only. A human must establish a real session before the separate
// signed-in acceptance journey; never override auth or log session contents.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('configured guest remains at Login across protected routes', (
    t,
  ) async {
    await entry.main();
    await t.pump();
    await t.pump(const Duration(seconds: 2));
    expect(HomeBackendConfig.enabled, isTrue);
    expect(
      Supabase.instance.client.auth.currentSession,
      isNull,
      reason:
          'Guest test requires no session; never signs an existing user out.',
    );
    final container = ProviderScope.containerOf(
      t.element(find.byType(CustomerApp)),
    );
    expect(
      container.read(homeRepositoryProvider),
      isA<SupabaseHomeRepository>(),
    );
    final router = container.read(appRouterProvider);
    for (final path in [
      '/home',
      '/categories',
      '/account',
      '/orders',
      '/cart',
      '/notifications',
      '/product/prod-chennai-01',
      '/store/store-tnagar-01',
    ]) {
      router.go(path);
      await t.pump();
      await t.pump(const Duration(milliseconds: 700));
      expect(
        router.routeInformationProvider.value.uri.path,
        '/login',
        reason: path,
      );
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(HomeScreen), findsNothing);
    }
    debugPrint(
      'MYOON_AUTH guest guards PASS; signed-in journey BLOCKED: human login required',
    );
    await binding.convertFlutterSurfaceToImage();
    await t.pump(const Duration(milliseconds: 300));
    final frames = Timer.periodic(
      const Duration(milliseconds: 100),
      (_) => binding.scheduleFrame(),
    );
    try {
      await binding
          .takeScreenshot('03_configured_guest_guards')
          .timeout(const Duration(seconds: 30));
    } finally {
      frames.cancel();
    }
  });
}
