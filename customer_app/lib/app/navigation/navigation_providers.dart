import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Shared by the route wrapper and shell for the original Home reselect action.
/// Owns only viewport state; it does not change any Home business state.
final homeScrollControllerProvider = Provider.autoDispose<ScrollController>((
  ref,
) {
  final controller = ScrollController();
  ref.onDispose(controller.dispose);
  return controller;
});
