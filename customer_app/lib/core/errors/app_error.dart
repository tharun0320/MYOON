import 'dart:async';

import 'package:flutter/foundation.dart';

import 'network_exception_stub.dart'
    if (dart.library.io) 'network_exception_io.dart';

/// What the client can honestly say about a failure. The kinds describe the
/// transport or response, never a server-side cause such as a database outage.
/// An empty result is not an error and has no kind here.
enum AppErrorKind {
  offline,
  timeout,
  serviceUnavailable,
  serverFailure,
  notFound,
  unauthorized,
  forbidden,
  rateLimited,
  malformedResponse,
  unexpected,
}

/// Typed failure safe to keep in state: it holds no raw message, so SQL text,
/// hostnames or tokens from an underlying exception can never reach the UI.
@immutable
class AppError implements Exception {
  const AppError(this.kind, {this.statusCode, this.causeType});

  final AppErrorKind kind;
  final int? statusCode;

  /// Runtime type of the underlying exception, for development logs only.
  final String? causeType;

  factory AppError.fromStatus(int statusCode) => AppError(switch (statusCode) {
    401 => AppErrorKind.unauthorized,
    403 => AppErrorKind.forbidden,
    404 || 410 => AppErrorKind.notFound,
    408 => AppErrorKind.timeout,
    429 => AppErrorKind.rateLimited,
    502 || 503 || 504 => AppErrorKind.serviceUnavailable,
    >= 500 && < 600 => AppErrorKind.serverFailure,
    _ => AppErrorKind.unexpected,
  }, statusCode: statusCode);

  factory AppError.from(Object error) {
    if (error is AppError) return error;
    final causeType = error.runtimeType.toString();
    if (isNetworkUnreachable(error)) {
      return AppError(AppErrorKind.offline, causeType: causeType);
    }
    if (error is TimeoutException) {
      return AppError(AppErrorKind.timeout, causeType: causeType);
    }
    if (error is FormatException || error is TypeError) {
      return AppError(AppErrorKind.malformedResponse, causeType: causeType);
    }
    return AppError(AppErrorKind.unexpected, causeType: causeType);
  }

  bool get isRetryable => switch (kind) {
    AppErrorKind.notFound ||
    AppErrorKind.unauthorized ||
    AppErrorKind.forbidden => false,
    _ => true,
  };

  String get title => switch (kind) {
    AppErrorKind.offline => 'You’re offline',
    AppErrorKind.timeout => 'This is taking too long',
    AppErrorKind.serviceUnavailable => 'Service temporarily unavailable',
    AppErrorKind.serverFailure => 'Something went wrong on our end',
    AppErrorKind.notFound => 'Not found',
    AppErrorKind.unauthorized => 'Session expired',
    AppErrorKind.forbidden => 'Not allowed',
    AppErrorKind.rateLimited => 'Too many requests',
    AppErrorKind.malformedResponse ||
    AppErrorKind.unexpected => 'Something went wrong',
  };

  String get message => switch (kind) {
    AppErrorKind.offline => 'Check your connection and try again.',
    AppErrorKind.timeout => 'The request timed out. Please try again.',
    AppErrorKind.serviceUnavailable => 'Please try again shortly.',
    AppErrorKind.serverFailure => 'Please try again in a moment.',
    AppErrorKind.notFound => 'This is no longer available.',
    AppErrorKind.unauthorized => 'Please sign in again to continue.',
    AppErrorKind.forbidden => 'You don’t have access to this.',
    AppErrorKind.rateLimited => 'Please wait a moment and try again.',
    AppErrorKind.malformedResponse =>
      'We received an unexpected response. Please try again.',
    AppErrorKind.unexpected => 'Please try again.',
  };

  @override
  bool operator ==(Object other) =>
      other is AppError &&
      other.kind == kind &&
      other.statusCode == statusCode &&
      other.causeType == causeType;

  @override
  int get hashCode => Object.hash(kind, statusCode, causeType);

  @override
  String toString() => 'AppError(${kind.name}, status: $statusCode)';
}

/// Structured development log. It records the type of the cause, not its
/// message, and compiles away outside debug builds.
void logAppError(String operation, AppError error, [StackTrace? stack]) {
  if (!kDebugMode) return;
  debugPrint(
    '[AppError] operation=$operation kind=${error.kind.name} '
    'status=${error.statusCode} cause=${error.causeType}',
  );
  if (stack != null) debugPrint(stack.toString());
}
