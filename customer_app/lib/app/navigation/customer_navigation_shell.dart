import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../features/account/presentation/widgets/profile_completion_coordinator.dart';
import '../../features/categories/presentation/providers/categories_providers.dart';
import 'customer_tabs.dart';
import 'original_bottom_navigation_bar.dart';
import 'navigation_providers.dart';

/// Owns application navigation; Home remains an independent feature view.
/// StatefulShellRoute owns mounted per-branch navigators and their page state.
class CustomerNavigationShell extends ConsumerWidget {
  const CustomerNavigationShell({super.key, required this.navigationShell});
  final StatefulNavigationShell navigationShell;

  static const barHeight = 70.0;
  static const horizontalInset = 14.0;
  static const bottomGap = 12.0;
  static const contentGap = 12.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final homeScrollController = ref.watch(homeScrollControllerProvider);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final selectedTab = customerTabs.indexWhere(
      (tab) => tab.branchIndex == navigationShell.currentIndex,
    );
    return ProfileCompletionCoordinator(
      enabled: navigationShell.currentIndex == 0,
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: Stack(
          children: [
            // Reserve space at the shell boundary, without editing Home's widget
            // tree or relying on each feature to pad its last item correctly.
            Positioned.fill(
              bottom: bottomInset + bottomGap + barHeight + contentGap,
              child: MediaQuery.removePadding(
                context: context,
                removeBottom: true,
                child: navigationShell,
              ),
            ),
            Positioned(
              left: horizontalInset,
              right: horizontalInset,
              bottom: bottomInset + bottomGap,
              child: OriginalBottomNavigationBar(
                currentIndex: selectedTab,
                onTap: (index) {
                  final tab = customerTabs[index];
                  final branch = tab.branchIndex;
                  if (branch == null) {
                    if (kDebugMode) {
                      ScaffoldMessenger.of(context)
                        ..clearSnackBars()
                        ..showSnackBar(
                          SnackBar(
                            content: Text(
                              '${tab.label}: Screen not implemented yet',
                            ),
                            behavior: SnackBarBehavior.floating,
                            margin: EdgeInsets.fromLTRB(
                              16,
                              0,
                              16,
                              bottomInset + bottomGap + barHeight + contentGap,
                            ),
                          ),
                        );
                    }
                    return;
                  }
                  if (branch == 0 && branch == navigationShell.currentIndex) {
                    if (homeScrollController.hasClients) {
                      homeScrollController.animateTo(
                        0,
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeOut,
                      );
                    }
                    // Home is already its branch root. Preserve the debug entry
                    // beneath it rather than replacing the whole route stack.
                    return;
                  }
                  if (branch == 1 && branch == navigationShell.currentIndex) {
                    final categoriesScrollController = ref.read(
                      categoriesScrollControllerProvider,
                    );
                    if (categoriesScrollController.hasClients) {
                      categoriesScrollController.animateTo(
                        0,
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeOut,
                      );
                    }
                    return;
                  }
                  navigationShell.goBranch(
                    branch,
                    initialLocation: branch == navigationShell.currentIndex,
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
