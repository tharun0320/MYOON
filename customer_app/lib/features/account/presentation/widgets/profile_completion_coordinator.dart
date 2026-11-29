import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/profile_completion_provider.dart';
import 'profile_completion_dialog.dart';

/// Wraps customer authenticated navigation and coordinates one-time display
/// of [ProfileCompletionDialog] after successful authentication.
class ProfileCompletionCoordinator extends ConsumerStatefulWidget {
  const ProfileCompletionCoordinator({
    super.key,
    required this.child,
    this.enabled = true,
  });

  final Widget child;
  final bool enabled;

  @override
  ConsumerState<ProfileCompletionCoordinator> createState() =>
      _ProfileCompletionCoordinatorState();
}

class _ProfileCompletionCoordinatorState
    extends ConsumerState<ProfileCompletionCoordinator> {
  bool _dialogOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !widget.enabled) return;
      _checkEligibility(ref.read(profileCompletionProvider));
    });
  }

  @override
  void didUpdateWidget(ProfileCompletionCoordinator oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.enabled && !oldWidget.enabled) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !widget.enabled) return;
        _checkEligibility(ref.read(profileCompletionProvider));
      });
    }
  }

  void _checkEligibility(ProfileCompletionState state) {
    if (!widget.enabled) return;
    if (state.status == ProfileCompletionStatus.eligible &&
        !_dialogOpen &&
        mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _dialogOpen || !widget.enabled) return;
        if (ref.read(profileCompletionProvider).status ==
            ProfileCompletionStatus.eligible) {
          _showDialog();
        }
      });
    }
  }

  Future<void> _showDialog() async {
    _dialogOpen = true;
    ref.read(profileCompletionProvider.notifier).setDialogShowing(true);
    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        useRootNavigator: true,
        routeSettings: const RouteSettings(name: '/profile-completion'),
        builder: (dialogContext) => const ProfileCompletionDialog(),
      );
    } catch (_) {
      // Catch any unexpected navigation aborts cleanly
    } finally {
      _dialogOpen = false;
      if (mounted) {
        ref.read(profileCompletionProvider.notifier).setDialogShowing(false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<ProfileCompletionState>(profileCompletionProvider, (prev, next) {
      _checkEligibility(next);
    });

    return widget.child;
  }
}
