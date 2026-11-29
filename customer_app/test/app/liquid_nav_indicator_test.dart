import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/app/navigation/liquid_nav_indicator.dart';
import 'package:wearnow_customer/core/theme/app_colors.dart';

void main() {
  const size = Size(380, 62);
  const span = 76.0, rest = 72.0, inset = 7.0;

  LiquidNavPainter painter(LiquidEdges e) => LiquidNavPainter(
    edges: () => e,
    restWidth: rest,
    tabSpan: span,
    forward: () => true,
    color: AppColors.lavender,
    verticalInset: inset,
    radius: 16,
  );

  test('at rest the liquid is exactly the original rounded pill', () {
    final path = painter(const LiquidEdges(2, 74)).pathFor(size);
    final pill = RRect.fromLTRBR(
      2,
      inset,
      74,
      size.height - inset,
      const Radius.circular(16),
    );
    expect(path.getBounds(), pill.outerRect);
    for (final p in [
      const Offset(38, 31),
      const Offset(4, 31),
      const Offset(38, inset + 1),
    ]) {
      expect(path.contains(p), pill.contains(p), reason: '$p');
    }
    expect(path.contains(const Offset(2.5, inset + .5)), isFalse); // corner
  });

  test('stretched liquid is one connected shape with a narrowed neck', () {
    final path = painter(const LiquidEdges(2, 230)).pathFor(size);
    final mid = (2 + 230) / 2;
    // Connected through the middle...
    expect(path.contains(Offset(mid, size.height / 2)), isTrue);
    // ...but thinner there than at the leading end.
    expect(path.contains(Offset(mid, inset + 3)), isFalse);
    expect(path.contains(const Offset(215, inset + 3)), isTrue);
  });

  test('springs: leading edge leads, trailing follows, both settle', () {
    final motion = LiquidMotion(
      from: const LiquidEdges(2, 74),
      to: const LiquidEdges(230, 302),
      tabSpan: span,
    );
    final early = motion.at(.08);
    // Fast leading spring (ω₀ 19, ζ .55) runs ahead of the slow trailing one.
    expect(early.right - 74, greaterThan((early.left - 2) * 2));
    final end = motion.at(LiquidMotion.duration.inMilliseconds / 1000);
    expect(end.left, closeTo(230, 1.5));
    expect(end.right, closeTo(302, 1.5));
    var maxRight = 0.0;
    for (var t = 0.0; t < .7; t += .01) {
      final e = motion.at(t);
      expect(e.left, lessThanOrEqualTo(e.right));
      if (e.right > maxRight) maxRight = e.right;
    }
    // Elastic settle: the fast spring's ~12.6% overshoot of the 228 px trip.
    expect(maxRight - 302, inInclusiveRange(20, 32));
  });

  test('spring matches the reference step response from rest', () {
    final spring = EdgeSpring(omega: 19, zeta: .55, start: 0, target: 1);
    for (final t in [.02, .05, .1, .2, .4]) {
      final wd = 19 * math.sqrt(1 - .55 * .55);
      final expected =
          1 -
          math.exp(-.55 * 19 * t) *
              (math.cos(wd * t) + (.55 * 19 / wd) * math.sin(wd * t));
      expect(spring.position(t), closeTo(expected, 1e-9));
    }
    expect(spring.velocityAt(0), closeTo(0, 1e-9));
  });

  test('redirect keeps position and velocity continuous', () {
    final first = LiquidMotion(
      from: const LiquidEdges(2, 74),
      to: const LiquidEdges(230, 302),
      tabSpan: span,
    );
    const t = .09;
    final v = first.velocityAt(t);
    final second = LiquidMotion(
      from: first.at(t),
      to: const LiquidEdges(78, 150),
      tabSpan: span,
      leftVelocity: v.left,
      rightVelocity: v.right,
    );
    expect(second.at(0).left, closeTo(first.at(t).left, 1e-6));
    expect(second.velocityAt(0).right, closeTo(v.right, 1e-6));
    final end = second.at(.9);
    expect(end.left, closeTo(78, 1));
    expect(end.right, closeTo(150, 1));
  });
}
