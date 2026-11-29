// Explicit diagnostic target. No shopping providers or customer-data writes.
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/config/supabase_config.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final check = _verifyReadOnly();
  runApp(
    MaterialApp(
      home: Scaffold(
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: FutureBuilder<String>(
                future: check,
                builder: (context, result) => Text(
                  result.data ??
                      'Checking development address access (read-only)…',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

Future<String> _verifyReadOnly() async {
  const config = SupabaseDevelopmentConfig.environment();
  if (!kDebugMode ||
      !const bool.fromEnvironment('MYOON_PHONE_ADDRESS_READONLY') ||
      !config.enabled ||
      config.projectRef != 'lwjkngivfhgkliqiucwv' ||
      const bool.fromEnvironment('MYOON_ADDRESS_BACKEND')) {
    return 'Read-only check blocked by configuration.';
  }
  try {
    config.validate();
    // Same SDK storage/session initialization as the normal app; no token export.
    await Supabase.initialize(
      url: config.url,
      publishableKey: config.publishableKey,
      debug: false,
    );
    final client = Supabase.instance.client;
    final localUser = client.auth.currentUser;
    if (localUser == null) {
      return 'Manual sign-in is required. No data was changed.';
    }
    final verified = await client.auth.getUser().timeout(
      const Duration(seconds: 15),
    );
    if (verified.user?.id != localUser.id) {
      return 'Identity verification failed. No data was changed.';
    }
    final result = await client
        .rpc('address_list')
        .timeout(const Duration(seconds: 15));
    final rows = await client
        .from('customer_addresses')
        .select('id,user_id')
        .timeout(const Duration(seconds: 15));
    final rpcIds = (result['addresses'] as List)
        .map((row) => row['id'])
        .toSet();
    final rowIds = rows.map((row) => row['id']).toSet();
    final matches =
        client.auth.currentUser?.id == localUser.id &&
        rows.every((row) => row['user_id'] == localUser.id) &&
        rpcIds.length == rowIds.length &&
        rpcIds.containsAll(rowIds);
    debugPrint(
      'MYOON_ADDRESS_READONLY: ${jsonEncode({'project_ref': config.projectRef, 'authenticated': true, 'address_count': rows.length, 'ownership_and_rpc_match': matches, 'address_gate': false})}',
    );
    return matches
        ? 'Authenticated development address read passed. No data was changed.'
        : 'Read-only ownership check failed. No data was changed.';
  } catch (_) {
    // Never print exceptions, credentials or address response payloads.
    debugPrint('MYOON_ADDRESS_READONLY: check failed; no writes attempted');
    return 'Read-only check failed. No data was changed.';
  }
}
