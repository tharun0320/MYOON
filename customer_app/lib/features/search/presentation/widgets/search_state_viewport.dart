import 'package:flutter/widgets.dart';

/// Keeps original centered/empty-state layout when it fits, and lets it scroll
/// when large text or the Android keyboard leaves insufficient vertical space.
class SearchStateViewport extends StatelessWidget {
  const SearchStateViewport({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => SingleChildScrollView(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: constraints.maxHeight,
          minWidth: constraints.maxWidth,
        ),
        child: IntrinsicHeight(child: child),
      ),
    ),
  );
}
