import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/core/errors/app_error.dart';

void main() {
  group('status classification', () {
    final expected = {
      401: AppErrorKind.unauthorized,
      403: AppErrorKind.forbidden,
      404: AppErrorKind.notFound,
      429: AppErrorKind.rateLimited,
      500: AppErrorKind.serverFailure,
      503: AppErrorKind.serviceUnavailable,
      418: AppErrorKind.unexpected,
    };
    expected.forEach((status, kind) {
      test('$status becomes ${kind.name}', () {
        expect(AppError.fromStatus(status).kind, kind);
      });
    });

    test('a server outage is never reported as not found', () {
      for (final status in [500, 502, 503, 504]) {
        expect(AppError.fromStatus(status).kind, isNot(AppErrorKind.notFound));
      }
    });
  });

  group('exception classification', () {
    test('network, timeout and malformed responses', () {
      expect(
        AppError.from(const SocketException('x')).kind,
        AppErrorKind.offline,
      );
      expect(AppError.from(TimeoutException('x')).kind, AppErrorKind.timeout);
      expect(
        AppError.from(const FormatException('x')).kind,
        AppErrorKind.malformedResponse,
      );
      expect(AppError.from(StateError('x')).kind, AppErrorKind.unexpected);
    });

    test('an existing AppError passes through unchanged', () {
      const error = AppError(AppErrorKind.forbidden, statusCode: 403);
      expect(AppError.from(error), same(error));
    });
  });

  group('safe presentation', () {
    const secret =
        'SQLSTATE 42P01 relation users at db.internal:5432 token=abc';

    test('raw exception text never reaches the customer or toString', () {
      final error = AppError.from(Exception(secret));
      for (final text in [error.title, error.message, error.toString()]) {
        expect(text, isNot(contains('SQLSTATE')));
        expect(text, isNot(contains('db.internal')));
        expect(text, isNot(contains('token')));
      }
    });

    test('no copy claims a database or other server-side cause', () {
      for (final kind in AppErrorKind.values) {
        final error = AppError(kind);
        expect(
          '${error.title} ${error.message}'.toLowerCase(),
          isNot(contains('database')),
        );
      }
    });

    test('only failures a retry can fix offer one', () {
      expect(AppError.fromStatus(503).isRetryable, isTrue);
      expect(AppError.fromStatus(429).isRetryable, isTrue);
      expect(AppError.fromStatus(401).isRetryable, isFalse);
      expect(AppError.fromStatus(403).isRetryable, isFalse);
      expect(AppError.fromStatus(404).isRetryable, isFalse);
    });
  });
}
