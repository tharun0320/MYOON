import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:wearnow_customer/core/dev/dev_failure_simulation.dart';
import 'package:wearnow_customer/core/errors/app_error.dart';
import 'package:wearnow_customer/features/categories/data/repositories/dev_failure_categories_repository.dart';
import 'package:wearnow_customer/features/categories/data/repositories/preview_categories_repository.dart';
import 'package:wearnow_customer/features/home/data/repositories/dev_failure_home_repository.dart';
import 'package:wearnow_customer/features/home/data/repositories/home_repository.dart';
import 'package:wearnow_customer/features/home/data/repositories/preview_home_repository.dart';
import 'package:wearnow_customer/features/home/presentation/screens/home_screen.dart';

Future<ValueNotifier<DevFailureConfig>> _pump(
  WidgetTester tester,
  DevFailureConfig initial, {
  Size size = const Size(412, 915),
  double scale = 1,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  final config = ValueNotifier(initial);
  addTearDown(config.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        homeRepositoryProvider.overrideWithValue(
          DevFailureHomeRepository(
            const PreviewHomeRepository(),
            () => config.value,
          ),
        ),
      ],
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: const HomeScreen(),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await tester.pump(const Duration(seconds: 1));
  return config;
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  const productsDown = DevFailureConfig(
    scenario: DevFailureScenario.serverUnavailable,
    target: DevFailureTarget.homeProducts,
  );

  testWidgets('a failed section keeps the rest of Home and retries', (
    tester,
  ) async {
    final config = await _pump(tester, productsDown);

    expect(find.text('Nearby Stores'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Couldn’t load products'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Please try again shortly.'), findsOneWidget);

    config.value = const DevFailureConfig();
    await tester.tap(find.text('Try Again'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Couldn’t load products'), findsNothing);
  });

  for (final (scenario, title) in [
    (DevFailureScenario.offline, 'You’re offline'),
    (DevFailureScenario.timeout, 'This is taking too long'),
    (DevFailureScenario.serverUnavailable, 'Service temporarily unavailable'),
    (DevFailureScenario.serverFailure, 'Something went wrong on our end'),
    (DevFailureScenario.notFound, 'Not found'),
    (DevFailureScenario.forbidden, 'Not allowed'),
    (DevFailureScenario.rateLimited, 'Too many requests'),
    (DevFailureScenario.malformed, 'Something went wrong'),
    (DevFailureScenario.unexpected, 'Something went wrong'),
  ]) {
    testWidgets('${scenario.name} shows its own full-screen message', (
      tester,
    ) async {
      await _pump(tester, DevFailureConfig(scenario: scenario));
      expect(find.text(title), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('empty content is not presented as an error', (tester) async {
    await _pump(
      tester,
      const DevFailureConfig(
        scenario: DevFailureScenario.empty,
        target: DevFailureTarget.homeStores,
      ),
    );
    expect(
      find.text('Choose a shopping location to see nearby stores.'),
      findsOneWidget,
    );
    expect(find.text('Try Again'), findsNothing);
  });

  testWidgets('skeletons show while a section loads, then content', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(412, 915);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: HomeScreen())),
    );
    await tester.pump();
    expect(find.bySemanticsLabel('Loading nearby stores'), findsOneWidget);

    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.bySemanticsLabel('Loading nearby stores'), findsNothing);
    handle.dispose();
  });

  for (final (size, scale) in [
    (const Size(320, 480), 1.0),
    (const Size(360, 640), 2.0),
  ]) {
    testWidgets('error states fit at $size / ${scale}x', (tester) async {
      await _pump(
        tester,
        const DevFailureConfig(scenario: DevFailureScenario.offline),
        size: size,
        scale: scale,
      );
      expect(tester.takeException(), isNull);
      expect(find.text('You’re offline'), findsOneWidget);
    });
  }

  test('simulated failures use the shared classification', () async {
    const config = DevFailureConfig(scenario: DevFailureScenario.notFound);
    final repository = DevFailureCategoriesRepository(
      const PreviewCategoriesRepository(),
      () => config,
    );
    await expectLater(
      repository.getCategories(),
      throwsA(
        isA<AppError>().having((e) => e.kind, 'kind', AppErrorKind.notFound),
      ),
    );
  });

  test('the controls are off unless explicitly enabled', () {
    expect(DevFailureControls.enabled, isFalse);
  });
}
