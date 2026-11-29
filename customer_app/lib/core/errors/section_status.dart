import 'package:flutter/foundation.dart';

import 'app_error.dart';

/// Load status of one independently failing part of a screen.
@immutable
class SectionStatus {
  const SectionStatus({this.isLoading = false, this.error});

  static const loading = SectionStatus(isLoading: true);
  static const idle = SectionStatus();

  final bool isLoading;
  final AppError? error;

  bool get hasError => error != null;
}
