import 'dart:io';

import 'package:integration_test/integration_test_driver_extended.dart';

Future<void> main() async {
  final directory = Directory('docs/screenshots/profile_completion');
  await directory.create(recursive: true);
  await integrationDriver(
    onScreenshot: (
      String name,
      List<int> bytes, [
      Map<String, Object?>? arguments,
    ]) async {
      final file = File('${directory.path}/$name.png');
      await file.writeAsBytes(bytes);
      return true;
    },
  );
}
