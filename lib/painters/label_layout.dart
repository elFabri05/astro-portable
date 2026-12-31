import 'dart:typed_data';
import 'dart:ui';

/// Places labels around a wheel as close as possible to their own longitudes,
/// with none overlapping another or a line.
///
/// [boxOf] gives the bounds of a label drawn at a longitude, relative to the
/// centre of the wheel. [lines] are the longitudes of radial lines to keep
/// clear of. Labels keep their order around the wheel, and stay on their own
/// side of a line unless that would take them much further away.
///
/// Returns the longitudes to draw at, unwrapped (they may fall outside
/// 0-360°), or null if there is no room for all the labels.
List<double>? placeLabels(
    List<double> longitudes, Rect Function(int label, double longitude) boxOf,
    {List<double> lines = const []}) {
  const step = 0.5; // degrees between the candidate places of a label
  const reach = 180; // candidates either side of the label's own longitude
  const states = 2 * reach + 1;
  const crossingCost = 900.0; // as much as being 30° away

  final n = longitudes.length;
  if (n == 0) return [];

  // Cut the wheel open in the middle of its widest gap, so that the labels
  // form a row from one side of the cut to the other.
  final sorted = [for (var i = 0; i < n; i++) i]..sort((a, b) {
      final byLongitude = longitudes[a].compareTo(longitudes[b]);
      return byLongitude != 0 ? byLongitude : a.compareTo(b);
    });
  var first = 0;
  var widest = -1.0;
  for (var k = 0; k < n; k++) {
    final before = longitudes[sorted[(k - 1) % n]] - (k == 0 ? 360 : 0);
    final gap = longitudes[sorted[k]] - before;
    if (gap > widest) {
      widest = gap;
      first = k;
    }
  }
  final order = [for (var k = 0; k < n; k++) sorted[(first + k) % n]];
  final cut = longitudes[order.first] - widest / 2;
  final own = [for (final i in order) cut + (longitudes[i] - cut) % 360];

  Offset direction(double longitude) => boxOf(order.first, longitude).center;
  final cutDirection = direction(cut);
  final lineDirections = [for (final line in lines) direction(line)];
  final unwrappedLines = [for (final line in lines) cut + (line - cut) % 360];

  // Find the cheapest row label by label: costs[s] is the least total cost of
  // the labels so far with the latest one at candidate s, and cameFrom[k][s]
  // the candidate of the label before it in that row.
  double longitudeAt(int k, int s) => own[k] + (s - reach) * step;
  final cameFrom = <Int32List>[];
  var costs = Float64List(states);
  var boxes = <Rect>[];
  for (var k = 0; k < n; k++) {
    final newCosts = Float64List(states);
    final newBoxes = <Rect>[];
    final from = Int32List(states);
    for (var s = 0; s < states; s++) {
      final longitude = longitudeAt(k, s);
      final box = boxOf(order[k], longitude);
      newBoxes.add(box);
      newCosts[s] = double.infinity;
      if (longitude <= cut ||
          longitude >= cut + 360 ||
          rayCrosses(cutDirection, box) ||
          lineDirections.any((d) => rayCrosses(d, box))) {
        continue;
      }
      var best = double.infinity;
      if (k == 0) {
        best = 0;
      } else {
        for (var p = 0; p < states; p++) {
          if (longitudeAt(k - 1, p) > longitude) break;
          if (costs[p] < best && !boxes[p].overlaps(box)) {
            best = costs[p];
            from[s] = p;
          }
        }
      }
      final shift = longitude - own[k];
      final crossings = unwrappedLines
          .where((line) => (line < longitude) != (line < own[k]))
          .length;
      newCosts[s] = best + shift * shift + crossings * crossingCost;
    }
    costs = newCosts;
    boxes = newBoxes;
    cameFrom.add(from);
  }

  var s = 0;
  for (var i = 1; i < states; i++) {
    if (costs[i] < costs[s]) s = i;
  }
  if (costs[s] == double.infinity) return null;
  final result = List.of(longitudes);
  for (var k = n - 1; k >= 0; k--) {
    // Added to the original longitude so that unmoved labels stay exact.
    result[order[k]] = longitudes[order[k]] + (s - reach) * step;
    s = cameFrom[k][s];
  }

  // Only neighbours were compared above; make sure of the rest.
  final placed = [for (var i = 0; i < n; i++) boxOf(i, result[i])];
  for (var i = 0; i < n; i++) {
    for (var j = i + 1; j < n; j++) {
      if (placed[i].overlaps(placed[j])) return null;
    }
  }
  return result;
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
