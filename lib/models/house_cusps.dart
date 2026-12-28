import 'package:flutter/foundation.dart';

/// The twelve house cusps and the chart angles, in ecliptic degrees.
@immutable
class HouseCusps {
  /// Longitude of each cusp; index 0 is the 1st house.
  final List<double> cusps;
  final double ascendant;
  final double midheaven;

  const HouseCusps({
    required this.cusps,
    required this.ascendant,
    required this.midheaven,
  });

  /// Longitude halfway through house [index] (0-based).
  double middleOf(int index) {
    final start = cusps[index];
    final width = (cusps[(index + 1) % 12] - start) % 360;
    return (start + width / 2) % 360;
  }
}

const _signs = [
  'Ari', 'Tau', 'Gem', 'Can', 'Leo', 'Vir', //
  'Lib', 'Sco', 'Sag', 'Cap', 'Aqu', 'Pis',
];

/// e.g. `12°34' Leo`.
String formatLongitude(double longitude) {
  final minutes = (longitude * 60).floor() % (360 * 60);
  final degrees = minutes ~/ 60;
  return "${degrees % 30}°${(minutes % 60).toString().padLeft(2, '0')}' "
      '${_signs[degrees ~/ 30]}';
}
