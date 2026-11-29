import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;

import 'app/app.dart';
import 'features/auth/domain/models/auth_user.dart';
import 'core/config/supabase_config.dart';
import 'features/auth/data/repositories/supabase_auth_repository.dart';
import 'features/auth/presentation/providers/auth_provider.dart';
import 'features/cart/presentation/providers/cart_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const config = SupabaseDevelopmentConfig.environment();
  if (!config.enabled) {
    runApp(
      ProviderScope(
        overrides: [cartPersistenceEnabledProvider.overrideWithValue(true)],
        child: const CustomerApp(),
      ),
    );
    return;
  }
  config.validate(); // Fail closed on invalid or legacy configuration.
  await Supabase.initialize(
    url: config.url,
    publishableKey: config.publishableKey,
    debug: false,
  );
  final repository = SupabaseAuthRepository(Supabase.instance.client);
  runApp(_ConfiguredApp(repository: repository));
}

class _ConfiguredApp extends StatefulWidget {
  const _ConfiguredApp({required this.repository});
  final SupabaseAuthRepository repository;
  @override
  State<_ConfiguredApp> createState() => _ConfiguredAppState();
}

class _ConfiguredAppState extends State<_ConfiguredApp> {
  @override
  void dispose() {
    widget.repository.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<AuthUser?>(
    stream: widget.repository.authStateChanges,
    initialData: widget.repository.currentUser,
    builder: (context, snapshot) => ProviderScope(
      // Recreate the root container on identity changes: no cross-customer cache reuse.
      key: ValueKey(snapshot.data?.id),
      overrides: [
        authRepositoryProvider.overrideWithValue(widget.repository),
        cartPersistenceEnabledProvider.overrideWithValue(true),
      ],
      child: const CustomerApp(),
    ),
  );
}
