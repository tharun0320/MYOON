import 'dart:convert';
import 'dart:io';

const quoteStore = 'store-concurrent';
const quoteAddress = '30000000-0000-0000-0000-000000000099';
const quoteRequest = '50000000-0000-0000-0000-000000000091';
const quoteId = 'da84e767-a106-4681-8e29-f529bfddf7d9';

/// Saved disposable PostgreSQL response, with only lifecycle metadata advanced
/// to the corrected contract and a current, deterministic test validity window.
Map<String, dynamic> readyQuoteJson({DateTime? now}) {
  final result = jsonDecode(
    File('test/features/checkout/fixtures/postgres_ready_saved.json')
        .readAsStringSync(),
  ) as Map<String, dynamic>;
  now ??= DateTime.now().toUtc();
  result['created_at'] = now
      .subtract(const Duration(seconds: 1))
      .toIso8601String();
  result['server_time'] = now.toIso8601String();
  result['expires_at'] = now.add(const Duration(minutes: 15)).toIso8601String();
  result['lifecycle'] = 'CURRENT';
  return result;
}
