import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:wearnow_customer/main.dart' as app;
import 'package:wearnow_customer/app/app.dart';
import 'package:wearnow_customer/app/routes.dart';
import 'package:wearnow_customer/features/addresses/presentation/address_provider.dart';
import 'package:wearnow_customer/features/cart/presentation/providers/cart_controller.dart';
import 'package:wearnow_customer/features/checkout/presentation/providers/checkout_draft_provider.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const phase = String.fromEnvironment('MYOON_ADDRESS_ACCEPTANCE_PHASE');
  const marker = 'MYOON ADDRESS TEST 20261107';
  const idKey = 'myoon.address.acceptance.fixture.id';
  const ownerKey = 'myoon.address.acceptance.fixture.owner';
  testWidgets('authorized physical address acceptance', (tester) async {
    void note(String text) => debugPrint('MYOON_ADDRESS_ACCEPTANCE: $text');
    Future<void> settle() async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
    }

    Future<void> until(bool Function() condition) async {
      final deadline = DateTime.now().add(const Duration(seconds: 40));
      while (!condition()) {
        if (DateTime.now().isAfter(deadline)) {
          throw StateError('Acceptance step timed out');
        }
        await settle();
      }
    }

    void guard() {
      if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
        throw StateError('MYOON not foreground; input stopped');
      }
    }

    Future<void> tap(Finder target) async {
      guard();
      await tester.ensureVisible(target);
      await settle();
      guard();
      await tester.tap(target);
      await settle();
    }

    Future<void> fill(String key, String value) async {
      final target = find.byKey(Key('saved-address-$key'));
      guard();
      await tester.ensureVisible(target);
      await settle();
      guard();
      await tester.enterText(target, value);
      await settle();
    }

    await app.main();
    await settle();
    final client = Supabase.instance.client;
    final user = (await client.auth.getUser().timeout(
      const Duration(seconds: 15),
    )).user;
    expect(user != null, true, reason: 'Existing real session required');
    final owner = user!.id;
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(CustomerApp)),
    );
    final router = container.read(appRouterProvider);
    final book = await container.read(addressBookProvider.future);
    expect(container.read(addressPersistenceActiveProvider), true);
    if (phase == 'create') {
      // A rerun must never create a second fixture.
      expect(
        prefs.getString(idKey) == null,
        true,
        reason: 'Existing acceptance UUID requires reconciliation',
      );
      expect(
        book.addresses.isEmpty,
        true,
        reason: 'Baseline changed; preserve existing addresses and stop',
      );
      router.push('/account/addresses/new');
      await settle();
      await until(
        () => find.byKey(const Key('saved-address-name')).evaluate().isNotEmpty,
      );
      for (final entry in const {
        'name': marker,
        'phone': '9999999999',
        'line1': 'TEST ONLY — 1 Example Lane',
        'line2': 'TEST ONLY — initial fixture',
        'city': 'Chennai',
        'region': 'Tamil Nadu',
        'postalCode': '600001',
      }.entries) {
        await fill(entry.key, entry.value);
      }
      FocusManager.instance.primaryFocus?.unfocus();
      await settle();
      await tap(find.text('Save address'));
      await until(
        () => container.read(addressBookProvider).value?.addresses.length == 1,
      );
      await container.read(addressBookProvider.notifier).reload();
      await settle();
      final saved = container.read(addressBookProvider).requireValue;
      expect(saved.addresses.length, 1);
      final record = saved.addresses.single;
      expect(record.address.name == marker, true);
      expect(record.address.line2 == 'TEST ONLY — initial fixture', true);
      final rows = await client
          .from('customer_addresses')
          .select('id,user_id,recipient_name')
          .eq('id', record.id);
      expect(rows.length, 1);
      expect(rows.single['user_id'] == owner, true);
      expect(rows.single['recipient_name'] == marker, true);
      expect(saved.defaultId == record.id, true);
      await prefs.setString(idKey, record.id);
      await prefs.setString(ownerKey, owner);
      note(
        'CREATE_PASS id=${record.id} owner=$owner default=true fresh_read=true requests_settled=true',
      );
    } else if (phase == 'resume') {
      final id = prefs.getString(idKey);
      expect(id != null, true);
      expect(
        prefs.getString(ownerKey) == owner,
        true,
        reason: 'Session identity changed; stop',
      );
      expect(book.addresses.length, 1);
      final entry = book.addresses.single;
      expect(
        entry.id == id &&
            entry.address.name == marker &&
            entry.address.line2 == 'TEST ONLY — initial fixture',
        true,
      );
      note('RESTART_PASS session=true fresh_read=true');
      router.push('/account/addresses/$id/edit');
      await settle();
      await until(
        () =>
            find.byKey(const Key('saved-address-line2')).evaluate().isNotEmpty,
      );
      await fill('line2', 'TEST ONLY — edited fixture');
      FocusManager.instance.primaryFocus?.unfocus();
      await settle();
      await tap(find.text('Save address'));
      await until(
        () =>
            container
                .read(addressBookProvider)
                .value
                ?.addresses
                .single
                .address
                .line2 ==
            'TEST ONLY — edited fixture',
      );
      await container.read(addressBookProvider.notifier).reload();
      await settle();
      expect(
        container
                .read(addressBookProvider)
                .requireValue
                .addresses
                .single
                .address
                .line2 ==
            'TEST ONLY — edited fixture',
        true,
      );
      note('EDIT_PASS fresh_read=true');
      await container.read(cartControllerProvider.notifier).reload();
      await settle();
      final cart = container.read(cartControllerProvider).activeStore;
      if (cart == null) {
        note(
          'CHECKOUT_BLOCKED no own active store cart; no cart writes attempted',
        );
      } else {
        router.push('/checkout/${cart.storeId}');
        await settle();
        await until(() => find.text('Home Delivery').evaluate().isNotEmpty);
        expect(find.text('Store Pickup').evaluate().isEmpty, true);
        final action = tester.widget<ButtonStyleButton>(
          find.byKey(const Key('checkout-review-action')),
        );
        expect(action.onPressed == null, true);
        await until(
          () =>
              container
                  .read(checkoutDraftProvider(cart.storeId))
                  .address
                  .name ==
              marker,
        );
        note(
          'CHECKOUT_PASS delivery_only=true selected_fixture=true place_order_disabled=true',
        );
        router.pop();
        await settle();
      }
      // Serialized reload settles prior saves; verify exact UUID/owner/marker first.
      await container.read(addressBookProvider.notifier).reload();
      await settle();
      final rows = await client
          .from('customer_addresses')
          .select('id,user_id,recipient_name,line2')
          .eq('id', id!);
      expect(rows.length, 1);
      expect(
        rows.single['user_id'] == owner &&
            rows.single['recipient_name'] == marker &&
            rows.single['line2'] == 'TEST ONLY — edited fixture',
        true,
      );
      expect(
        container.read(addressBookProvider).requireValue.addresses.single.id ==
            id,
        true,
      );
      router.go('/account/addresses');
      await settle();
      await until(() => find.text(marker).evaluate().isNotEmpty);
      final card = find
          .ancestor(of: find.text(marker), matching: find.byType(Container))
          .first;
      await tap(find.descendant(of: card, matching: find.text('Delete')));
      await until(() => find.text('Delete address?').evaluate().isNotEmpty);
      await tap(find.widgetWithText(TextButton, 'Delete').last);
      await until(
        () =>
            container.read(addressBookProvider).value?.addresses.isEmpty ==
            true,
      );
      await container.read(addressBookProvider.notifier).reload();
      await settle();
      final absent = await client
          .from('customer_addresses')
          .select('id')
          .eq('id', id);
      expect(absent.isEmpty, true);
      expect(
        container.read(addressBookProvider).requireValue.addresses.isEmpty,
        true,
      );
      expect((await client.auth.getUser()).user?.id == owner, true);
      await prefs.remove(idKey);
      await prefs.remove(ownerKey);
      note(
        'DELETE_PASS id=$id owner=$owner exact_fixture_absent=true session_preserved=true',
      );
    } else {
      throw StateError('Explicit acceptance phase required');
    }
  }, timeout: const Timeout(Duration(minutes: 4)));
}
