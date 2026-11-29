import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wearnow_customer/core/theme/app_theme.dart';
import 'package:wearnow_customer/features/cart/data/cart_repository.dart';
import 'package:wearnow_customer/features/cart/presentation/providers/cart_controller.dart';
import 'package:wearnow_customer/features/cart/presentation/screens/cart_screen.dart';
import 'package:wearnow_customer/features/home/data/repositories/preview_home_repository.dart';
import 'package:wearnow_customer/features/products/data/repositories/preview_product_repository.dart';
import 'package:wearnow_customer/features/products/presentation/providers/product_providers.dart';

// Uses the real Android preferences plugin, isolated from the owner's cart key.
class _DeviceTestStore implements CartLocalStore {
  static const key = 'myoon.cart.integration.local.acceptance';
  @override
  Future<String?> read() async {
    final preferences = await SharedPreferences.getInstance();
    // Force a native read rather than accepting Dart's in-memory cache.
    await preferences.reload();
    return preferences.getString(key);
  }

  @override
  Future<void> write(String value) async {
    if (!await (await SharedPreferences.getInstance()).setString(key, value)) {
      throw StateError('Android test preference write failed');
    }
  }
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'persistent guest cart survives repository and scope recreation',
    (t) async {
      const products = PreviewProductRepository(PreviewHomeRepository());
      final store = _DeviceTestStore();
      ProviderContainer? container;
      var converted = false;
      Future<void> settle() async {
        for (var i = 0; i < 5; i++) {
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 100)),
          );
          await t.pump(const Duration(milliseconds: 100));
        }
      }

      Future<void> mount() async {
        final repo = CartRepository(
          local: store,
          products: products,
          currentUserId: () => null,
        );
        container = ProviderContainer(
          overrides: [
            cartPersistenceEnabledProvider.overrideWithValue(true),
            cartRepositoryProvider.overrideWithValue(repo),
            productRepositoryProvider.overrideWithValue(products),
          ],
        );
        await t.pumpWidget(
          UncontrolledProviderScope(
            container: container!,
            child: MaterialApp(theme: AppTheme.light, home: const CartScreen()),
          ),
        );
        final deadline = Stopwatch()..start();
        while (container!.read(cartControllerProvider).isInitializing &&
            deadline.elapsed < const Duration(seconds: 20)) {
          await settle();
        }
        expect(container!.read(cartControllerProvider).isInitializing, false);
        expect(container!.read(cartControllerProvider).loadError, isNull);
        await settle();
      }

      Future<void> shot(String name) async {
        if (!converted) {
          await t.runAsync(
            () => binding.convertFlutterSurfaceToImage().timeout(
              const Duration(seconds: 20),
            ),
          );
          converted = true;
        }
        await settle();
        final frames = Timer.periodic(
          const Duration(milliseconds: 100),
          (_) => binding.scheduleFrame(),
        );
        try {
          await t.runAsync(
            () => binding
                .takeScreenshot(name)
                .timeout(const Duration(seconds: 20)),
          );
        } finally {
          frames.cancel();
        }
        expect(t.takeException(), isNull);
      }

      await t.runAsync(() async {
        await (await SharedPreferences.getInstance()).remove(
          _DeviceTestStore.key,
        );
      });
      try {
        await mount();
        final controller = container!.read(cartControllerProvider.notifier);
        final added = await t.runAsync(
          () => controller.add(
            'prod-chennai-01',
            const CartOptions(size: 'S', color: 'Red'),
          ),
        );
        expect(added!.changed, true);
        await settle();
        var line = container!.read(cartControllerProvider).lines.values.single;
        final updated = await t.runAsync(
          () => controller.setQuantity(line.selection, 2),
        );
        expect(updated!.changed, true);
        await settle();
        line = container!.read(cartControllerProvider).lines.values.single;
        expect(line.quantity, 2);
        await shot('01_persistent_guest_quantity_two');
        final removed = await t.runAsync(
          () => controller.remove(line.selection),
        );
        expect(removed!.changed, true);
        expect(container!.read(cartControllerProvider).lines, isEmpty);
        final restored = await t.runAsync(
          () =>
              controller.restore(removed.removed!, index: removed.removedIndex),
        );
        expect(restored!.changed, true);
        await t.pumpWidget(const SizedBox.shrink());
        container!.dispose();
        container = null;
        await mount();
        final saved = container!
            .read(cartControllerProvider)
            .lines
            .values
            .single;
        expect(saved.quantity, 2);
        expect(saved.selection.productId, 'prod-chennai-01');
        expect(saved.options.color, 'Red');
        expect(saved.totalMinor, saved.unitPrice.unitMinor * 2);
        await shot('02_guest_restored_from_android_storage');
      } finally {
        await t.pumpWidget(const SizedBox.shrink());
        container?.dispose();
        await t.runAsync(() async {
          await (await SharedPreferences.getInstance()).remove(
            _DeviceTestStore.key,
          );
        });
      }
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
