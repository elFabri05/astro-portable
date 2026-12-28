import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/aspect.dart';
import '../models/body_position.dart';
import '../models/celestial_body_definition.dart';
import '../models/house_cusps.dart';
import '../models/place.dart';
import '../services/ephemeris_service.dart';
import '../services/place_service.dart';

// ── State ───────────────────────────────────────────────────────────────

@immutable
class ChartState {
  final DateTime utcTime;
  final Place place;
  final Set<String> enabledBodyIds;
  final List<BodyPosition> positions;
  final List<Aspect> aspects;

  /// Null when the place has no known coordinates.
  final HouseCusps? houses;
  final bool isComputing;

  const ChartState({
    required this.utcTime,
    this.place = Place.device,
    required this.enabledBodyIds,
    this.positions = const [],
    this.aspects = const [],
    this.houses,
    this.isComputing = false,
  });

  ChartState copyWith({
    DateTime? utcTime,
    Place? place,
    Set<String>? enabledBodyIds,
    List<BodyPosition>? positions,
    List<Aspect>? aspects,
    HouseCusps? Function()? houses,
    bool? isComputing,
  }) =>
      ChartState(
        utcTime: utcTime ?? this.utcTime,
        place: place ?? this.place,
        enabledBodyIds: enabledBodyIds ?? this.enabledBodyIds,
        positions: positions ?? this.positions,
        aspects: aspects ?? this.aspects,
        houses: houses != null ? houses() : this.houses,
        isComputing: isComputing ?? this.isComputing,
      );
}

// ── Notifier ─────────────────────────────────────────────────────────────

class ChartNotifier extends StateNotifier<ChartState> {
  final EphemerisService _ephemeris;
  final PlaceService _placeService;
  bool _placeChosen = false;

  /// Last known device location, shown at once while a new fix is obtained.
  Place? _currentPlace;

  ChartNotifier(this._ephemeris, this._placeService)
      : super(ChartState(
          utcTime: DateTime.now().toUtc(),
          enabledBodyIds: Set.unmodifiable(kDefaultOnIds),
        )) {
    _recompute();
    _defaultToCurrentPlace();
  }

  // ── Public API ─────────────────────────────────────────────────────

  void stepHour(int delta) => _applyTime(state.utcTime.add(Duration(hours: delta)));
  void stepDay(int delta) => _applyTime(state.utcTime.add(Duration(days: delta)));

  void stepMonth(int delta) {
    final t = state.utcTime;
    final totalMonths = t.year * 12 + (t.month - 1) + delta;
    final newYear = totalMonths ~/ 12;
    final newMonth = totalMonths % 12 + 1;
    final lastDay = DateTime.utc(newYear, newMonth + 1, 0).day;
    final newDay = t.day.clamp(1, lastDay);
    _applyTime(DateTime.utc(newYear, newMonth, newDay, t.hour, t.minute, t.second));
  }

  void stepYear(int delta) {
    final t = state.utcTime;
    final newYear = t.year + delta;
    // Clamp Feb 29 to Feb 28 in non-leap years.
    final lastDay = DateTime.utc(newYear, t.month + 1, 0).day;
    final newDay = t.day.clamp(1, lastDay);
    _applyTime(DateTime.utc(newYear, t.month, newDay, t.hour, t.minute, t.second));
  }

  /// Cast the chart for the moment clocks in [place] show [wallClock].
  void setChart(DateTime wallClock, Place place) {
    _placeChosen = true;
    state = state.copyWith(place: place);
    _applyTime(place.toUtc(wallClock));
  }

  /// Return to the current time and the device's location.
  /// Throws [LocationUnavailable], keeping the shown place, if the location
  /// has never been found.
  Future<void> resetToNow() async {
    _placeChosen = false;
    state = state.copyWith(place: _currentPlace);
    _applyTime(DateTime.now().toUtc());
    try {
      await _moveToCurrentPlace();
    } on LocationUnavailable {
      if (_currentPlace == null) rethrow;
    }
  }

  void toggleBody(String bodyId) {
    final enabled = Set<String>.from(state.enabledBodyIds);
    if (enabled.contains(bodyId)) {
      enabled.remove(bodyId);
    } else {
      enabled.add(bodyId);
    }
    state = state.copyWith(enabledBodyIds: Set.unmodifiable(enabled));
    _recompute();
  }

  // ── Internal ───────────────────────────────────────────────────────

  /// Start at the device's location, unless the user picks a place first.
  /// The instant is unchanged: planets keep their longitudes, and the houses
  /// become available.
  Future<void> _defaultToCurrentPlace() async {
    try {
      await _moveToCurrentPlace();
    } catch (e) {
      debugPrint('[Place] Keeping device time zone: $e');
    }
  }

  Future<void> _moveToCurrentPlace() async {
    final place = await _placeService.currentPlace();
    _currentPlace = place;
    if (mounted && !_placeChosen) {
      state = state.copyWith(place: place);
      _recompute();
    }
  }

  void _applyTime(DateTime utc) {
    state = state.copyWith(utcTime: utc);
    _recompute();
  }

  void _recompute() {
    state = state.copyWith(isComputing: true);
    // All Swiss Ephemeris calls are synchronous but fast (~1 ms total).
    // Run in a microtask so the UI can render the "computing" state first.
    Future.microtask(() {
      final positions = _ephemeris
          .computeAll(state.utcTime, state.enabledBodyIds);

      final fanned = _applyFanOut(positions);

      final ids = fanned.map((p) => p.bodyId).toList();
      final lons = fanned.map((p) => p.longitude).toList();
      final aspects = computeAspects(lons, ids);

      final lat = state.place.latitude, lon = state.place.longitude;
      final houses = lat == null || lon == null
          ? null
          : _ephemeris.computeHouses(state.utcTime, lat, lon);

      state = state.copyWith(
        positions: fanned,
        aspects: aspects,
        houses: () => houses,
        isComputing: false,
      );
    });
  }

  // ── Fan-out collision avoidance ────────────────────────────────────

  static const double _minSeparationDeg = 8.0;

  List<BodyPosition> _applyFanOut(List<BodyPosition> positions) {
    if (positions.length <= 1) return positions;

    // Sort by longitude, keeping the original objects paired with indices.
    final indexed = positions
        .asMap()
        .entries
        .toList()
      ..sort((a, b) => a.value.longitude.compareTo(b.value.longitude));

    // Group into clusters where adjacent bodies are within _minSeparationDeg.
    final clusters = <List<MapEntry<int, BodyPosition>>>[];
    var current = [indexed.first];

    for (int i = 1; i < indexed.length; i++) {
      final gap =
          indexed[i].value.longitude - indexed[i - 1].value.longitude;
      // Also handle wrap-around at 360°.
      if (gap < _minSeparationDeg) {
        current.add(indexed[i]);
      } else {
        clusters.add(current);
        current = [indexed[i]];
      }
    }
    clusters.add(current);

    // Check for a wrap-around cluster spanning 0°/360°.
    if (clusters.length >= 2) {
      final first = clusters.first.first.value.longitude;
      final last = clusters.last.last.value.longitude;
      if ((360.0 - last + first) < _minSeparationDeg) {
        // Merge last cluster into first.
        clusters.first.insertAll(0, clusters.removeLast());
      }
    }

    // Build display-longitude map.
    final displayLon = <int, double>{};
    for (final cluster in clusters) {
      if (cluster.length == 1) {
        displayLon[cluster.first.key] = cluster.first.value.longitude;
      } else {
        // Measure from the first body so a cluster spanning 0° Aries
        // averages to a point inside it, not on the far side of the wheel.
        final first = cluster.first.value.longitude;
        final centroid = first + cluster
                .map((e) => (e.value.longitude - first) % 360.0)
                .reduce((a, b) => a + b) /
            cluster.length;
        final spread = math.max(
            _minSeparationDeg * (cluster.length - 1),
            _minSeparationDeg);
        final half = spread / 2;
        for (int i = 0; i < cluster.length; i++) {
          final offset = cluster.length == 1
              ? 0.0
              : -half + (spread * i / (cluster.length - 1));
          displayLon[cluster[i].key] = (centroid + offset) % 360.0;
        }
      }
    }

    return [
      for (int i = 0; i < positions.length; i++)
        positions[i].withDisplayLongitude(displayLon[i] ?? positions[i].longitude)
    ];
  }
}

// ── Provider ─────────────────────────────────────────────────────────────

final chartProvider = StateNotifierProvider<ChartNotifier, ChartState>(
  (ref) => ChartNotifier(
      EphemerisService.instance, ref.watch(placeServiceProvider)),
);
