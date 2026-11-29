import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_colors.dart';
import '../data/models/location_model.dart';
import '../data/current_location_service.dart';
import '../data/shopping_area_options.dart';
import 'controllers/current_location_controller.dart';
import 'controllers/location_controller.dart';
import 'controllers/location_state.dart';

class ShoppingLocationScreen extends ConsumerStatefulWidget {
  const ShoppingLocationScreen({super.key});
  @override
  ConsumerState<ShoppingLocationScreen> createState() =>
      _ShoppingLocationScreenState();
}

class _ShoppingLocationScreenState
    extends ConsumerState<ShoppingLocationScreen> {
  LocationModel? _selected;
  @override
  void initState() {
    super.initState();
    _selected = switch (ref.read(locationControllerProvider)) {
      LocationSelected(:final location) => location,
      LocationResolved(:final location) => location,
      _ => null,
    };
  }

  void _back() => context.canPop() ? context.pop() : context.go('/home');
  @override
  Widget build(BuildContext context) {
    final options = ref.watch(shoppingAreaOptionsProvider);
    final canConfirm = _selected != null && options.contains(_selected);
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        title: const Text(
          'Location Setup',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        leading: IconButton(
          tooltip: 'Back',
          onPressed: _back,
          icon: const Icon(LucideIcons.chevronLeft),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
          children: [
            Center(
              child: Container(
                width: 80,
                height: 80,
                decoration: const BoxDecoration(
                  color: AppColors.lavenderTint,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  LucideIcons.navigation,
                  size: 40,
                  color: AppColors.secondary,
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Set Your Location',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Choose a shopping location for this app session. This is separate from your delivery address.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.4,
                color: AppColors.textBody,
              ),
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.lavenderTint,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                options.isEmpty
                    ? 'Your location is used only on this device to sort nearby boutiques. It is not saved to your account.'
                    : 'Development preview · area options are approximate area centres and do not verify store availability or delivery coverage.',
                key: const ValueKey('shopping-location-note'),
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.5,
                  color: AppColors.primaryDark,
                ),
              ),
            ),
            const SizedBox(height: 20),
            _CurrentLocationAction(onLocated: _back),
            if (options.isNotEmpty) ...[
              const SizedBox(height: 24),
              const Text(
                'SELECT MANUALLY',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: 16),
            ],
            for (final area in options)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Semantics(
                  selected: _selected == area,
                  child: Material(
                    color: _selected == area
                        ? AppColors.lavenderTint
                        : AppColors.background,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(
                        color: _selected == area
                            ? AppColors.primary
                            : AppColors.border,
                        width: _selected == area ? 2 : 1,
                      ),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => setState(() => _selected = area),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 16,
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              LucideIcons.mapPin,
                              size: 18,
                              color: AppColors.secondary,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                area.displayAddress,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: _selected == area
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: _selected == area
                                      ? AppColors.primaryDark
                                      : AppColors.textPrimary,
                                ),
                              ),
                            ),
                            if (_selected == area)
                              const Icon(
                                LucideIcons.check,
                                size: 18,
                                color: AppColors.primary,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            if (options.isNotEmpty) ...[
              const SizedBox(height: 24),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.lavenderTint,
                  foregroundColor: AppColors.primaryDark,
                  minimumSize: const Size.fromHeight(48),
                  padding: const EdgeInsets.all(16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: const BorderSide(color: AppColors.lavenderBorder),
                  ),
                ),
                onPressed: canConfirm
                    ? () {
                        ref
                            .read(locationControllerProvider.notifier)
                            .selectLocation(_selected!);
                        _back();
                      }
                    : null,
                child: const Text('Confirm Manual Location'),
              ),
            ] else
              const SizedBox(height: 12),
            TextButton(
              onPressed: () {
                ref.read(locationControllerProvider.notifier).resetLocation();
                _back();
              },
              child: const Text('Browse without a location'),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Use Current Location": the only place the OS location prompt is shown.
class _CurrentLocationAction extends ConsumerWidget {
  const _CurrentLocationAction({required this.onLocated});
  final VoidCallback onLocated;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final request = ref.watch(currentLocationRequestProvider);
    final failure = request.failure;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          key: const ValueKey('use-current-location'),
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(48),
            padding: const EdgeInsets.all(16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          onPressed: request.locating
              ? null
              : () async {
                  final located = await ref
                      .read(currentLocationRequestProvider.notifier)
                      .useCurrentLocation();
                  if (located && context.mounted) onLocated();
                },
          icon: request.locating
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    semanticsLabel: 'Finding your location',
                  ),
                )
              : const Icon(LucideIcons.locateFixed, size: 18),
          label: Text(
            request.locating
                ? 'Finding your location…'
                : 'Use Current Location',
          ),
        ),
        if (failure != null) ...[
          const SizedBox(height: 12),
          Container(
            key: const ValueKey('current-location-failure'),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  liveRegion: true,
                  child: Text(
                    currentLocationFailureMessage(failure),
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.45,
                      color: AppColors.textBody,
                    ),
                  ),
                ),
                if (failure == CurrentLocationFailureKind.permanentlyDenied ||
                    failure == CurrentLocationFailureKind.serviceDisabled)
                  TextButton(
                    onPressed: () => ref
                        .read(currentLocationRequestProvider.notifier)
                        .openSettingsFor(failure),
                    child: Text(
                      failure == CurrentLocationFailureKind.serviceDisabled
                          ? 'Open Location Settings'
                          : 'Open App Settings',
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
