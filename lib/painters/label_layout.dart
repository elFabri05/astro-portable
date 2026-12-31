import 'dart:typed_data';
import 'dart:ui';

/// Where a label goes: a longitude, and a row counted inwards from 0.
typedef LabelPlace = ({double longitude, int row});

/// Places labels around a wheel as close as possible to their own longitudes,
/// with none overlapping another or a line.
///
/// [boxOf] gives the bounds of a label drawn at a place, relative to the
/// centre of the wheel, or null if the label may not go there. Row 0 must be
/// allowed everywhere. Labels further in than row 0 are only used when crowded,
/// and leave room for a connector running out along their longitude. [lines] are the longitudes of radial lines to keep
/// clear of. Labels keep their order around the wheel, and stay on their own
/// side of a line unless that would take them much further away.
///
/// Returns the places to draw at, with unwrapped longitudes (they may fall
/// outside 0-360°), or null if there is no room for all the labels.
List<LabelPlace>? placeLabels(List<double> longitudes,
    Rect? Function(int label, double longitude, int row) boxOf,
    {int rows = 1, List<double> lines = const []}) {
  const step = 0.5; // degrees between the candidate places of a label
  const reach = 180; // candidates either side of the label's own longitude
  const width = 2 * reach + 1;
  final states = width * rows; // each candidate longitude, row by row
  const crossingCost = 900.0; // as much as being 30° away
  const rowCost = 25.0; // as much as being 5° away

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

  Offset direction(double longitude) => boxOf(order.first, longitude, 0)!.center;
  final cutDirection = direction(cut);
  final lineDirections = [for (final line in lines) direction(line)];
  final unwrappedLines = [for (final line in lines) cut + (line - cut) % 360];

  // Find the cheapest arrangement label by label. For the latest label at
  // candidate s, costs[s] is the least total cost of the labels so far, and
  // previous[k][s] the candidate of the label before it in that arrangement.
  double longitudeAt(int k, int s) => own[k] + (s % width - reach) * step;
  final placed = <List<_Placed?>>[];
  final previous = <Int32List>[];
  var costs = Float64List(states);

  // Whether label k fits at [place] when label k - 1 is at p. With more rows,
  // labels before that one can be in the way too.
  bool fits(int k, _Placed place, int p) {
    final checked = rows == 1 ? 1 : 2 * rows;
    for (var j = k - 1; j >= 0 && j >= k - checked; j--) {
      if (place.conflictsWith(placed[j][p]!)) return false;
      p = previous[j][p];
    }
    return true;
  }

  for (var k = 0; k < n; k++) {
    final newCosts = Float64List(states)
      ..fillRange(0, states, double.infinity);
    final places = List<_Placed?>.filled(states, null);
    final from = Int32List(states);
    final cheapestFirst = [
      if (k > 0)
        for (var p = 0; p < states; p++)
          if (costs[p] < double.infinity) p
    ]..sort((a, b) => costs[a].compareTo(costs[b]));
    for (var s = 0; s < states; s++) {
      final longitude = longitudeAt(k, s);
      if (longitude <= cut || longitude >= cut + 360) continue;
      final row = s ~/ width;
      final box = boxOf(order[k], longitude, row);
      if (box == null ||
          rayCrosses(cutDirection, box) ||
          lineDirections.any((d) => rayCrosses(d, box))) {
        continue;
      }
      final place = _Placed(box, row == 0 ? null : direction(longitude));
      var best = double.infinity;
      if (k == 0) {
        best = 0;
      } else {
        for (final p in cheapestFirst) {
          if (longitudeAt(k - 1, p) <= longitude && fits(k, place, p)) {
            best = costs[p];
            from[s] = p;
            break;
          }
        }
      }
      if (best == double.infinity) continue;
      places[s] = place;
      final shift = longitude - own[k];
      final crossings = unwrappedLines
          .where((line) => (line < longitude) != (line < own[k]))
          .length;
      newCosts[s] =
          best + shift * shift + crossings * crossingCost + row * rowCost;
    }
    costs = newCosts;
    placed.add(places);
    previous.add(from);
  }

  var s = 0;
  for (var i = 1; i < states; i++) {
    if (costs[i] < costs[s]) s = i;
  }
  if (costs[s] == double.infinity) return null;
  final result = List<LabelPlace>.filled(n, (longitude: 0, row: 0));
  final chosen = <_Placed>[];
  for (var k = n - 1; k >= 0; k--) {
    // Added to the original longitude so that unmoved labels stay exact.
    result[order[k]] = (
      longitude: longitudes[order[k]] + (s % width - reach) * step,
      row: s ~/ width
    );
    chosen.add(placed[k][s]!);
    s = previous[k][s];
  }

  // Only labels near each other were compared above; make sure of the rest.
  for (var i = 0; i < n; i++) {
    for (var j = i + 1; j < n; j++) {
      if (chosen[i].conflictsWith(chosen[j])) return null;
    }
  }
  return result;
}

/// A label's bounds, and the direction its connector passes the rows outside
/// its own, if any.
class _Placed {
  final Rect box;
  final Offset? connector;

  _Placed(this.box, this.connector);

  bool conflictsWith(_Placed other) =>
      box.overlaps(other.box) ||
      _connectorCrosses(other) ||
      other._connectorCrosses(this);

  bool _connectorCrosses(_Placed other) =>
      connector != null && rayCrosses(connector!, other.box.inflate(1));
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
