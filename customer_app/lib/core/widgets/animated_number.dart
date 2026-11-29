import 'package:flutter/material.dart';

import '../commerce/commerce_models.dart';
import '../theme/app_motion.dart';

/// Rolling number text, the native counterpart of SwiftUI's
/// `.contentTransition(.numericText())`.
///
/// When [text] changes, only the characters that differ (aligned from the
/// right, so place values line up) slide vertically and cross-fade: upward
/// when [value] grows, downward when it shrinks. Unchanged characters stay
/// still. The final [Text] always defines the layout size, so surrounding
/// layout never jumps mid-animation; at rest it is a plain [Text].
///
/// [value] only decides direction (pass exact integers such as paise or a
/// count — never doubles). With reduced motion, or when the text is
/// unchanged, nothing animates.
class AnimatedNumber extends StatefulWidget {
  const AnimatedNumber({
    super.key,
    required this.value,
    required this.text,
    this.style,
    this.textAlign,
    this.duration = AppMotion.standard,
    this.curve = AppMotion.curve,
  });

  /// A count such as "3" or "3 items".
  factory AnimatedNumber.count(
    int count, {
    Key? key,
    String? suffix,
    TextStyle? style,
    TextAlign? textAlign,
  }) => AnimatedNumber(
    key: key,
    value: count,
    text: suffix == null ? '$count' : '$count$suffix',
    style: style,
    textAlign: textAlign,
  );

  /// A confirmed [Money] amount in Indian rupee formatting (from paise).
  factory AnimatedNumber.money(
    Money money, {
    Key? key,
    TextStyle? style,
    TextAlign? textAlign,
  }) => AnimatedNumber(
    key: key,
    value: money.unitMinor,
    text: money.formatted,
    style: style,
    textAlign: textAlign,
  );

  final int value;
  final String text;
  final TextStyle? style;
  final TextAlign? textAlign;
  final Duration duration;
  final Curve curve;

  @override
  State<AnimatedNumber> createState() => _AnimatedNumberState();
}

class _AnimatedNumberState extends State<AnimatedNumber>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  )..addStatusListener(_onStatus);
  String? _from;
  int _direction = 1;

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && mounted) {
      setState(() => _from = null);
    }
  }

  @override
  void didUpdateWidget(AnimatedNumber old) {
    super.didUpdateWidget(old);
    if (old.text == widget.text) return;
    final reduce =
        MediaQuery.disableAnimationsOf(context) ||
        widget.duration == Duration.zero;
    if (reduce) {
      _controller.stop();
      _from = null;
      return;
    }
    // A rapid second change starts from what is currently showing.
    _from = old.text;
    _direction = widget.value >= old.value ? 1 : -1;
    _controller
      ..duration = widget.duration
      ..forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final finalText = Text(
      widget.text,
      style: widget.style,
      textAlign: widget.textAlign,
    );
    final from = _from;
    if (from == null) return finalText;

    final alignment = switch (widget.textAlign) {
      TextAlign.right || TextAlign.end => Alignment.centerRight,
      TextAlign.center => Alignment.center,
      _ => Alignment.centerLeft,
    };
    return Stack(
      children: [
        // Holds the final size; hidden visually but kept for semantics.
        Opacity(opacity: 0, alwaysIncludeSemantics: true, child: finalText),
        Positioned.fill(
          child: ExcludeSemantics(
            child: OverflowBox(
              minWidth: 0,
              maxWidth: double.infinity,
              alignment: alignment,
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, _) => _Rolling(
                  from: from,
                  to: widget.text,
                  t: widget.curve.transform(_controller.value),
                  direction: _direction,
                  style: widget.style,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Rolling extends StatelessWidget {
  const _Rolling({
    required this.from,
    required this.to,
    required this.t,
    required this.direction,
    required this.style,
  });

  final String from, to;
  final double t;
  final int direction;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final a = from.characters.toList();
    final b = to.characters.toList();
    final n = a.length > b.length ? a.length : b.length;
    String? at(List<String> chars, int i) {
      final index = i - (n - chars.length);
      return index < 0 ? null : chars[index];
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < n; i++)
          if (at(a, i) == at(b, i))
            Text(at(b, i)!, style: style)
          else
            ClipRect(
              child: Stack(
                alignment: Alignment.center,
                children: [
                  if (at(a, i) case final old?)
                    FractionalTranslation(
                      translation: Offset(0, -direction * t),
                      child: Opacity(
                        opacity: (1 - t).clamp(0, 1),
                        child: Text(old, style: style),
                      ),
                    ),
                  if (at(b, i) case final next?)
                    FractionalTranslation(
                      translation: Offset(0, direction * (1 - t)),
                      child: Opacity(
                        opacity: t.clamp(0, 1),
                        child: Text(next, style: style),
                      ),
                    ),
                ],
              ),
            ),
      ],
    );
  }
}
