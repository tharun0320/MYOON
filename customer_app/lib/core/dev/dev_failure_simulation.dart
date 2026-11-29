import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../errors/app_error.dart';

/// Development-only failure simulation. It is reachable only in debug builds
/// started with `--dart-define=WEARNOW_DEV_FAILURE_CONTROLS=true`, and it
/// never contacts a backend: repositories keep returning preview fixtures.
abstract final class DevFailureControls {
  static const enabled =
      kDebugMode && bool.fromEnvironment('WEARNOW_DEV_FAILURE_CONTROLS');
}

enum DevFailureScenario {
  success('Success'),
  loading('Slow loading'),
  empty('Empty'),
  offline('Offline'),
  timeout('Timeout'),
  serverUnavailable('503'),
  serverFailure('500'),
  notFound('404'),
  unauthorized('401'),
  forbidden('403'),
  rateLimited('429'),
  malformed('Malformed'),
  unexpected('Unexpected');

  const DevFailureScenario(this.label);
  final String label;
}

enum DevFailureTarget {
  everything('Everything'),
  homeStores('Home stores'),
  homeProducts('Home products'),
  categories('Categories');

  const DevFailureTarget(this.label);
  final String label;
}

@immutable
class DevFailureConfig {
  const DevFailureConfig({
    this.scenario = DevFailureScenario.success,
    this.target = DevFailureTarget.everything,
  });

  final DevFailureScenario scenario;
  final DevFailureTarget target;

  bool applies(DevFailureTarget request) =>
      target == DevFailureTarget.everything || target == request;

  /// Runs [real] unless this configuration simulates something else for
  /// [request].
  Future<T> run<T>(
    DevFailureTarget request,
    Future<T> Function() real,
    T empty, {
    Duration latency = const Duration(milliseconds: 500),
    Duration slow = const Duration(seconds: 8),
  }) async {
    if (!applies(request)) return real();
    switch (scenario) {
      case DevFailureScenario.success:
        return real();
      case DevFailureScenario.loading:
        await Future<void>.delayed(slow);
        return real();
      case DevFailureScenario.empty:
        await Future<void>.delayed(latency);
        return empty;
      default:
        await Future<void>.delayed(latency);
    }
    throw switch (scenario) {
      DevFailureScenario.offline => const AppError(AppErrorKind.offline),
      DevFailureScenario.timeout => TimeoutException('Simulated timeout'),
      DevFailureScenario.serverUnavailable => AppError.fromStatus(503),
      DevFailureScenario.serverFailure => AppError.fromStatus(500),
      DevFailureScenario.notFound => AppError.fromStatus(404),
      DevFailureScenario.unauthorized => AppError.fromStatus(401),
      DevFailureScenario.forbidden => AppError.fromStatus(403),
      DevFailureScenario.rateLimited => AppError.fromStatus(429),
      DevFailureScenario.malformed => const FormatException('Simulated'),
      _ => StateError('Simulated'),
    };
  }
}

class DevFailureConfigNotifier extends Notifier<DevFailureConfig> {
  @override
  DevFailureConfig build() => const DevFailureConfig();

  void set(DevFailureConfig config) => state = config;
}

final devFailureConfigProvider =
    NotifierProvider<DevFailureConfigNotifier, DevFailureConfig>(
      DevFailureConfigNotifier.new,
    );
