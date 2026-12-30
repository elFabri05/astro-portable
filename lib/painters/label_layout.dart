import 'dart:ui';

/// Spreads labels along a circle until none of them overlap.
///
/// [boxes] are the label bounds relative to their anchor points, and [at] maps
/// a longitude to its anchor on the canvas. Labels keep their order around the
/// circle and stay as close to their own longitude as the others allow.
///
/// Returns the longitudes to draw at, unwrapped (they may fall slightly outside
/// 0-360°), or null if there is no room for all the labels.
List<double>? spreadLabels(
    List<double> longitudes, List<Rect> boxes, Offset Function(double) at) {
  const step = 0.25; // degrees each label of an overlapping pair moves
  const maxPasses = 600;

  final order = [for (var i = 0; i < longitudes.length; i++) i]
    ..sort((a, b) {
      final byLongitude = longitudes[a].compareTo(longitudes[b]);
      return byLongitude != 0 ? byLongitude : a.compareTo(b);
    });
  final result = List.of(longitudes);
  final rects = [
    for (var i = 0; i < boxes.length; i++) boxes[i].shift(at(result[i]))
  ];
  void move(int i, double delta) {
    result[i] += delta;
    rects[i] = boxes[i].shift(at(result[i]));
  }

  for (var pass = 0; pass < maxPasses; pass++) {
    var clear = true;
    for (var m = 0; m < order.length; m++) {
      for (var n = m + 1; n < order.length; n++) {
        final a = order[m], b = order[n];
        if (!rects[a].overlaps(rects[b])) continue;
        clear = false;
        // Push apart the short way round, which may cross 0° Aries.
        final delta = result[b] - result[a] <= 180 ? step : -step;
        move(a, -delta);
        move(b, delta);
      }
    }
    if (clear) return result;
  }
  return null;
}
