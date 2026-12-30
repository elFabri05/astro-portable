import 'dart:math' as math;
import 'dart:ui';

import 'package:astro_portable/painters/label_layout.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Roughly a glyph with its degrees, on the wheel of a phone.
  const box = Rect.fromLTRB(-15, -8, 15, 18);
  Offset at(double lon) =>
      Offset.fromDirection(math.pi - lon * math.pi / 180, 108);

  List<double>? spread(List<double> lons) =>
      spreadLabels(lons, List.filled(lons.length, box), at);

  void expectClear(List<double> lons) {
    final rects = [for (final l in lons) box.shift(at(l))];
    for (var i = 0; i < rects.length; i++) {
      for (var j = i + 1; j < rects.length; j++) {
        expect(rects[i].overlaps(rects[j]), isFalse, reason: '$lons: $i, $j');
      }
    }
  }

  test('labels with room stay in place', () {
    expect(spread([10, 100, 200]), [10, 100, 200]);
    expect(spread([]), isEmpty);
  });

  test('close labels are separated in order, anywhere on the wheel', () {
    for (var lon = 0.0; lon < 350; lon += 5) {
      final result = spread([lon + 3, lon, lon + 3, lon + 9])!;
      expectClear(result);
      expect(result[1], lessThan(result[0]));
      expect(result[0], lessThan(result[2]));
      expect(result[2], lessThan(result[3]));
    }
  });

  test('labels either side of 0° Aries separate the short way', () {
    final result = spread([358, 2])!;
    expectClear(result);
    expect(result[0], inInclusiveRange(340, 358));
    expect(result[1], inInclusiveRange(2, 20));
  });

  test('reports when the labels cannot fit', () {
    expect(spread(List.filled(60, 0)), isNull);
  });
}
