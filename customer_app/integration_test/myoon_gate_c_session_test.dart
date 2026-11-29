import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:wearnow_customer/main.dart' as app;

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Gate C genuine development session preflight', (tester) async {
    debugPrint('MYOON_GATE_C: startup checkpoint');
    await tester.runAsync(
      () => app.main().timeout(const Duration(seconds: 40)),
    );
    await tester.pump();
    const url = String.fromEnvironment('SUPABASE_URL');
    expect(Uri.parse(url).host, 'lwjkngivfhgkliqiucwv.supabase.co');
    final client = Supabase.instance.client;
    if (client.auth.currentSession == null) {
      binding.reportData = {'session': 'MANUAL_GOOGLE_SIGN_IN_REQUIRED'};
      debugPrint('MYOON_GATE_C: MANUAL_GOOGLE_SIGN_IN_REQUIRED');
      return;
    }
    final response = await tester.runAsync(
      () => client.auth.getUser().timeout(const Duration(seconds: 15)),
    );
    final user = response?.user;
    expect(user, isNotNull, reason: 'Server-confirmed session required');
    final google = user!.identities?.any((i) => i.provider == 'google') == true;
    final primary = user.id.endsWith('9e58a2d5');
    binding.reportData = {
      'session': 'SERVER_VERIFIED',
      'googleIdentity': google,
      'primaryAccount': primary,
      'writes': 0,
    };
    debugPrint(
      'MYOON_GATE_C: serverVerified=true google=$google primary=$primary',
    );
  });
}
