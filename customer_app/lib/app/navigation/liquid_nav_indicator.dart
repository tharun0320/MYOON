import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Horizontal extent of the liquid at one instant, in bar-local pixels.
@immutable
class LiquidEdges {
  const LiquidEdges(this.left, this.right);
  final double left;
  final double right;
  double get width => right - left;
  double get center => (left + right) / 2;
}

/// Underdamped spring for one edge, in pixels. From rest (y0 = start -
/// target, v0 = 0) this is exactly the owner reference step response
/// x(t) = 1 - e^(-ζω₀t)·[cos(ω_d t) + (ζω₀/ω_d)·sin(ω_d t)],
/// ω_d = ω₀·√(1-ζ²). The general form also carries an initial velocity so an
/// interrupted motion continues smoothly.
@immutable
class EdgeSpring {
  EdgeSpring({
    required this.omega,
    required this.zeta,
    required this.start,
    required this.target,
    this.velocity = 0,
  }) : _omegaD = omega * math.sqrt(1 - zeta * zeta);

  final double omega;
  final double zeta;
  final double start;
  final double target;
  final double velocity;
  final double _omegaD;

  double get _y0 => start - target;
  double get _b => (velocity + zeta * omega * _y0) / _omegaD;

  double position(double t) {
    final decay = math.exp(-zeta * omega * t);
    return target +
        decay * (_y0 * math.cos(_omegaD * t) + _b * math.sin(_omegaD * t));
  }

  double velocityAt(double t) {
    final decay = math.exp(-zeta * omega * t);
    final c = math.cos(_omegaD * t), s = math.sin(_omegaD * t);
    final y = _y0 * c + _b * s;
    final dy = -_y0 * _omegaD * s + _b * _omegaD * c;
    return decay * (dy - zeta * omega * y);
  }
}

/// Dual-spring liquid: the edge in the travel direction rides the fast
/// spring (ω₀ 19, ζ 0.55), the other edge the slow one (ω₀ 11, ζ 0.72). Each
/// edge is its tab-centre spring offset by half the resting pill width.
class LiquidMotion {
  LiquidMotion({
    required LiquidEdges from,
    required this.to,
    required this.tabSpan,
    double leftVelocity = 0,
    double rightVelocity = 0,
  }) : forward = to.center >= from.center {
    EdgeSpring spring(double start, double target, double v, bool lead) =>
        EdgeSpring(
          omega: lead ? leadOmega : trailOmega,
          zeta: lead ? leadZeta : trailZeta,
          start: start,
          target: target,
          velocity: v,
        );
    _left = spring(from.left, to.left, leftVelocity, !forward);
    _right = spring(from.right, to.right, rightVelocity, forward);
  }

  static const leadOmega = 19.0, leadZeta = .55;
  static const trailOmega = 11.0, trailZeta = .72;

  /// Long enough for the slow spring to settle within a fraction of a pixel.
  static const duration = Duration(milliseconds: 900);

  final LiquidEdges to;
  final double tabSpan;
  final bool forward;
  late final EdgeSpring _left;
  late final EdgeSpring _right;

  LiquidEdges at(double seconds) {
    final left = _left.position(seconds);
    final right = _right.position(seconds);
    return left <= right
        ? LiquidEdges(left, right)
        : LiquidEdges((left + right) / 2, (left + right) / 2);
  }

  ({double left, double right}) velocityAt(double seconds) =>
      (left: _left.velocityAt(seconds), right: _right.velocityAt(seconds));
}

/// Paints the liquid: rounded end caps joined by cubic Bézier contours that
/// thin into a neck as the shape stretches. At rest it is exactly the
/// original rounded selection pill.
class LiquidNavPainter extends CustomPainter {
  LiquidNavPainter({
    required this.edges,
    required this.restWidth,
    required this.tabSpan,
    required this.forward,
    required this.color,
    required this.verticalInset,
    required this.radius,
    super.repaint,
  });

  /// Current edges; read on every paint so only this layer repaints.
  final LiquidEdges Function() edges;
  final double restWidth;
  final double tabSpan;
  final bool Function() forward;
  final Color color;
  final double verticalInset;
  final double radius;

  /// Stretch beyond the resting pill, 0 (at rest) to 1 (two tabs or more).
  double stretchOf(LiquidEdges e) =>
      ((e.width - restWidth) / (tabSpan * 2)).clamp(0.0, 1.0);

  Path pathFor(Size size) {
    final raw = edges();
    final e = LiquidEdges(
      raw.left.clamp(0.0, size.width),
      raw.right.clamp(0.0, size.width),
    );
    final stretch = stretchOf(e);
    final fullHeight = size.height - verticalInset * 2;
    final cy = size.height / 2;
    // The leading end keeps its volume; the trailing end is pulled thinner.
    final leadHeight = fullHeight * (1 - .03 * stretch);
    final trailHeight = fullHeight * (1 - .15 * stretch);
    final isForward = forward();
    final hl = isForward ? trailHeight : leadHeight;
    final hr = isForward ? leadHeight : trailHeight;
    final rl = math.min(radius, hl / 2);
    final rr = math.min(radius, hr / 2);
    final topL = cy - hl / 2, botL = cy + hl / 2;
    final topR = cy - hr / 2, botR = cy + hr / 2;
    final span = math.max(0.0, e.width - rl - rr);
    // Neck: the middle of the contour sags inward while stretched.
    final neck = fullHeight * .14 * stretch;
    final c1 = e.left + rl + span * .3;
    final c2 = e.right - rr - span * .3;

    return Path()
      ..moveTo(e.left + rl, topL)
      ..cubicTo(c1, topL + neck, c2, topR + neck, e.right - rr, topR)
      ..arcToPoint(Offset(e.right, topR + rr), radius: Radius.circular(rr))
      ..lineTo(e.right, botR - rr)
      ..arcToPoint(Offset(e.right - rr, botR), radius: Radius.circular(rr))
      ..cubicTo(c2, botR - neck, c1, botL - neck, e.left + rl, botL)
      ..arcToPoint(Offset(e.left, botL - rl), radius: Radius.circular(rl))
      ..lineTo(e.left, topL + rl)
      ..arcToPoint(Offset(e.left + rl, topL), radius: Radius.circular(rl))
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      pathFor(size),
      Paint()
        ..color = color
        ..isAntiAlias = true,
    );
  }

  @override
  bool shouldRepaint(LiquidNavPainter old) =>
      old.color != color ||
      old.restWidth != restWidth ||
      old.tabSpan != tabSpan ||
      old.verticalInset != verticalInset ||
      old.radius != radius;
}
