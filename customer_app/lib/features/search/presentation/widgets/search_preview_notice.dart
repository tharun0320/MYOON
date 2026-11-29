import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

void showSearchPreviewNotice(BuildContext context, String message) {
  if (!kDebugMode) return;
  ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
}
