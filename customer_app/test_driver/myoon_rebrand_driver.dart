import 'dart:io';

import 'package:integration_test/integration_test_driver_extended.dart';

/// Shared screenshot driver for the Myoon rebrand review. Captures go to
/// MYOON_SHOT_DIR so existing feature evidence folders stay untouched.
Future<void> main() async {
  final directory = Directory(
    Platform.environment['MYOON_SHOT_DIR'] ?? 'docs/screenshots/myoon_rebrand',
  );
  await directory.create(recursive: true);
  await integrationDriver(
    onScreenshot:
        (
          String name,
          List<int> bytes, [
          Map<String, Object?>? arguments,
        ]) async {
          await File('${directory.path}/$name.png').writeAsBytes(bytes);
          return true;
        },
  );
}
