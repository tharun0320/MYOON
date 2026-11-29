import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/core/utils/distance_formatter.dart';

void main() {
  test('very short distances read as Under 100 m, never 0 m', () {
    expect(DistanceFormatter.format(0), 'Under 100 m');
    expect(DistanceFormatter.format(.0004), 'Under 100 m');
    expect(DistanceFormatter.format(.0999), 'Under 100 m');
    expect(DistanceFormatter.format(.1), '100 m');
    expect(DistanceFormatter.format(.8), '800 m');
    expect(DistanceFormatter.format(.9994), '999 m');
    expect(DistanceFormatter.format(1), '1.0 km');
    expect(DistanceFormatter.format(2.14), '2.1 km');
  });

  test('missing or invalid distances are hidden', () {
    for (final value in [null, double.nan, double.infinity, -0.5]) {
      expect(DistanceFormatter.format(value), isNull, reason: '$value');
      expect(DistanceFormatter.formatInline(value), isNull, reason: '$value');
    }
  });

  test('inline form displays a minimum of 100 m', () {
    expect(DistanceFormatter.formatInline(0), '100 m');
    expect(DistanceFormatter.formatInline(.0999), '100 m');
    expect(DistanceFormatter.formatInline(.1), '100 m');
    expect(DistanceFormatter.formatInline(.8), '800 m');
    expect(DistanceFormatter.formatInline(2.1), '2.1 km');
  });
}
