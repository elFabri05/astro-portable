import 'package:flutter/foundation.dart';
import 'package:timezone/timezone.dart' as tz;

/// Where the chart is cast. The place decides which time zone the chart's
/// wall-clock date and time are read in.
@immutable
class Place {
  final String name;
  final double? latitude;
  final double? longitude;

  /// IANA zone name, or null to use the device's own time zone.
  final String? timeZone;

  const Place({
    required this.name,
    this.latitude,
    this.longitude,
    this.timeZone,
  });

  /// Used until the real location is known, or when it is unavailable.
  static const device = Place(name: 'Device time zone');

  /// Wall-clock time here at the instant [utc].
  DateTime toLocal(DateTime utc) {
    final zone = timeZone;
    return zone == null
        ? utc.toLocal()
        : tz.TZDateTime.from(utc, tz.getLocation(zone));
  }

  /// The UTC instant at which clocks here show the fields of [wallClock].
  /// Uses the zone's historical rules, including daylight saving.
  DateTime toUtc(DateTime wallClock) {
    final w = wallClock;
    final zone = timeZone;
    final local = zone == null
        ? DateTime(w.year, w.month, w.day, w.hour, w.minute, w.second)
        : tz.TZDateTime(tz.getLocation(zone), w.year, w.month, w.day, w.hour,
            w.minute, w.second);
    return DateTime.fromMillisecondsSinceEpoch(local.millisecondsSinceEpoch,
        isUtc: true);
  }

  /// e.g. `41.89° N, 12.51° E`, or null when the coordinates are unknown.
  String? get coordinates {
    final lat = latitude, lon = longitude;
    if (lat == null || lon == null) return null;
    return '${lat.abs().toStringAsFixed(2)}° ${lat < 0 ? 'S' : 'N'}, '
        '${lon.abs().toStringAsFixed(2)}° ${lon < 0 ? 'W' : 'E'}';
  }
}
