import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

void openCartPreview(BuildContext context) {
  final router = GoRouter.maybeOf(context);
  if (router != null) {
    router.push('/cart');
  } else {
    // Safe fallback for isolated component previews without application routing.
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        const SnackBar(
          content: Text('Shopping cart: Screen not implemented yet'),
        ),
      );
  }
}
