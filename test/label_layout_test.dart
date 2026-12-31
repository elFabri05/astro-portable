import 'dart:math' as math;
import 'dart:ui';

import 'package:astro_portable/painters/label_layout.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Roughly a glyph with its degrees, on the wheel of a phone.
  const size = Size(28, 26);
  Rect boxAt(double lon) => Rect.fromCenter(
      center: Offset.fromDirection(math.pi - lon * math.pi / 180, 108),
      width: size.width,
      height: size.height);

  List<double>? spread(List<double> lons, [List<double> lines = const []]) =>
      placeLabels(lons, (_, lon, __) => boxAt(lon), lines: lines)
          ?.map((place) => place.longitude)
          .toList();

  void expectClear(List<double> lons, [List<double> lines = const []]) {
    final rects = [for (final l in lons) boxAt(l)];
    for (var i = 0; i < rects.length; i++) {
      for (var j = i + 1; j < rects.length; j++) {
        expect(rects[i].overlaps(rects[j]), isFalse, reason: '$lons: $i, $j');
      }
      // Sample each line rather than trusting the layout's own geometry.
      for (final line in lines) {
        for (var r = 80.0; r < 130; r += 0.5) {
          final p = Offset.fromDirection(math.pi - line * math.pi / 180, r);
          expect(rects[i].deflate(0.01).contains(p), isFalse,
              reason: '$lons: $i crosses $line');
        }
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

  test('labels keep clear of lines, on their own side', () {
    for (var line = 0.0; line < 360; line += 5) {
      final lines = [line, line + 80, line + 180, line + 260];
      final lons = [(line - 1) % 360, (line + 1) % 360, (line + 4) % 360];
      final result = spread(lons, lines)!;
      expectClear(result, lines);
      double offset(int i) => (result[i] - line + 180) % 360 - 180;
      expect(offset(0), lessThan(0));
      expect(offset(1), greaterThan(0));
      expect(offset(2), greaterThan(offset(1)));
    }
  });

  test('a group shares the shift evenly, and does not move others', () {
    for (var lon = 0.0; lon < 360; lon += 15) {
      final result = spread([lon, lon + 1, lon + 2, lon + 120])!;
      expectClear(result);
      expect(result[1], closeTo(lon + 1, 3));
      expect(result[3], lon + 120);
    }
  });

  test('labels are no further apart than they need to be', () {
    for (var lon = 0.0; lon < 360; lon += 15) {
      final result = spread([lon, lon + 1])!;
      // One candidate place closer and they would overlap.
      expect(boxAt(result[0] + 0.5).overlaps(boxAt(result[1])), isTrue);
    }
  });

  test('a second row keeps a group closer, clear of its connectors', () {
    Rect inRow(double lon, int row) {
      final direction = Offset.fromDirection(math.pi - lon * math.pi / 180);
      return boxAt(lon).shift(direction * (-32.0 * row));
    }

    double furthest(List<double> lons, List<double> at) => [
          for (var i = 0; i < lons.length; i++) (at[i] - lons[i]).abs()
        ].reduce(math.max);

    // Around the bottom of the wheel, at 90°.
    final lons = [80.0, 83.0, 86.0, 89.0, 92.0, 95.0];
    final places =
        placeLabels(lons, (_, lon, row) => inRow(lon, row), rows: 2)!;
    expect(places.map((p) => p.row).toSet(), {0, 1});
    expect(furthest(lons, [for (final p in places) p.longitude]),
        lessThan(furthest(lons, spread(lons)!)));

    final rects = [for (final p in places) inRow(p.longitude, p.row)];
    for (var i = 0; i < rects.length; i++) {
      for (var j = 0; j < rects.length; j++) {
        if (i == j) continue;
        expect(rects[i].overlaps(rects[j]), isFalse, reason: '$i, $j');
        if (places[i].row == 0) continue;
        for (var r = 95.0; r < 125; r += 0.5) {
          final p = Offset.fromDirection(
              math.pi - places[i].longitude * math.pi / 180, r);
          expect(rects[j].contains(p), isFalse, reason: '$i crosses $j');
        }
      }
    }
  });

  test('reports when the labels cannot fit', () {
    expect(spread(List.filled(60, 0)), isNull);
  });
}
