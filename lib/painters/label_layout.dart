import 'dart:ui';

/// Spreads labels around a wheel until none overlap each other or a line.
///
/// [place] gives the centre of a label of some size at a longitude, relative to
/// the centre of the wheel. [lines] are the longitudes of radial lines to keep
/// clear of. Labels keep their order around the wheel and stay as close to
/// their own longitude as the rest allows.
///
/// Returns the longitudes to draw at, unwrapped (they may fall slightly outside
/// 0-360°), or null if there is no room for all the labels.
List<double>? spreadLabels(List<double> longitudes, List<Size> sizes,
    Offset Function(double longitude, Size size) place,
    {List<double> lines = const []}) {
  const step = 0.25; // degrees a label moves at a time
  const maxPasses = 600;

  final order = [for (var i = 0; i < longitudes.length; i++) i]
    ..sort((a, b) {
      final byLongitude = longitudes[a].compareTo(longitudes[b]);
      return byLongitude != 0 ? byLongitude : a.compareTo(b);
    });
  final result = List.of(longitudes);
  Rect rectOf(int i) => Rect.fromCenter(
      center: place(result[i], sizes[i]),
      width: sizes[i].width,
      height: sizes[i].height);
  final rects = [for (var i = 0; i < sizes.length; i++) rectOf(i)];
  final directions = [for (final line in lines) place(line, Size.zero)];
  void move(int i, double delta) {
    result[i] += delta;
    rects[i] = rectOf(i);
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
    for (var i = 0; i < rects.length; i++) {
      for (var l = 0; l < lines.length; l++) {
        if (!rayCrosses(directions[l], rects[i])) continue;
        clear = false;
        // Towards the side of the line the label is already on.
        move(i, (result[i] - lines[l]) % 360 < 180 ? step : -step);
      }
    }
    if (clear) return result;
  }
  return null;
}

/// Whether a ray from the origin towards [direction] crosses [rect], which must
/// not contain the origin.
bool rayCrosses(Offset direction, Rect rect) {
  final center = rect.center;
  if (direction.dx * center.dx + direction.dy * center.dy <= 0) return false;
  double side(Offset p) => direction.dx * p.dy - direction.dy * p.dx;
  final sides = [
    side(rect.topLeft),
    side(rect.topRight),
    side(rect.bottomLeft),
    side(rect.bottomRight),
  ];
  return sides.any((s) => s > 0) && sides.any((s) => s < 0);
}
