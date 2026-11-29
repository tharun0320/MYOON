import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/dev/dev_failure_simulation.dart';
import '../../core/theme/app_colors.dart';
import '../categories/presentation/providers/categories_providers.dart';
import '../home/presentation/providers/home_controller.dart';

export '../../core/dev/dev_failure_simulation.dart' show DevFailureControls;

/// Debug-only button opening the failure simulator. Screens show it only when
/// [DevFailureControls.enabled], which is constant false outside debug builds.
class DevFailureButton extends ConsumerWidget {
  const DevFailureButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config = ref.watch(devFailureConfigProvider);
    return FloatingActionButton.small(
      key: const Key('dev_failure_button'),
      heroTag: null,
      tooltip: 'Development failure simulator: ${config.scenario.label}',
      backgroundColor: config.scenario == DevFailureScenario.success
          ? AppColors.primary
          : AppColors.warning,
      foregroundColor: AppColors.onPrimary,
      onPressed: () => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (_) => const _DevFailureSheet(),
      ),
      child: const Icon(Icons.bug_report_rounded),
    );
  }
}

class _DevFailureSheet extends ConsumerWidget {
  const _DevFailureSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config = ref.watch(devFailureConfigProvider);
    void apply(DevFailureConfig next) {
      ref.read(devFailureConfigProvider.notifier).set(next);
      final home = ref.read(homeControllerProvider.notifier)..abandonRequests();
      final categories = ref.read(categoriesControllerProvider.notifier)
        ..abandonRequests();
      unawaited(home.refresh());
      unawaited(categories.refresh());
    }

    TextStyle heading() => GoogleFonts.plusJakartaSans(
      fontSize: 13,
      fontWeight: FontWeight.w700,
      color: AppColors.textPrimary,
    );

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'DEV ONLY: failure simulator',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: AppColors.primaryDark,
              ),
            ),
            const SizedBox(height: 12),
            Text('Applies to', style: heading()),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              children: [
                for (final target in DevFailureTarget.values)
                  ChoiceChip(
                    key: Key('dev_target_${target.name}'),
                    label: Text(target.label),
                    selected: config.target == target,
                    onSelected: (_) => apply(
                      DevFailureConfig(
                        scenario: config.scenario,
                        target: target,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text('Scenario', style: heading()),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              children: [
                for (final scenario in DevFailureScenario.values)
                  ChoiceChip(
                    key: Key('dev_scenario_${scenario.name}'),
                    label: Text(scenario.label),
                    selected: config.scenario == scenario,
                    onSelected: (_) => apply(
                      DevFailureConfig(
                        scenario: scenario,
                        target: config.target,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
