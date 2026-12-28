import 'dart:math' as math;

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../models/place.dart';

/// Why the device location could not be read, worded for the user.
class LocationUnavailable implements Exception {
  final String message;
  const LocationUnavailable(this.message);

  @override
  String toString() => message;
}

class _City {
  final Place place;
  final List<String> aliases;
  const _City(this.place, this.aliases);
}

/// Offline list of cities, ordered by descending population.
class CityIndex {
  final List<_City> _cities;
  CityIndex._(this._cities);

  factory CityIndex.parse(String tsv) => CityIndex._([
        for (final line in tsv.split('\n'))
          if (line.isNotEmpty) _parseLine(line),
      ]);

  static _City _parseLine(String line) {
    final c = line.split('\t');
    return _City(
      Place(
        name: [c[0], if (c[1].isNotEmpty) c[1], c[2]].join(', '),
        latitude: double.parse(c[3]),
        longitude: double.parse(c[4]),
        timeZone: c[5],
      ),
      c[6].split('|'),
    );
  }

  Iterable<Place> get places => _cities.map((c) => c.place);

  /// Cities matching [query], best first. Also accepts `lat, lon` in decimal
  /// degrees, which yields that exact point.
  List<Place> search(String query, {int limit = 30}) {
    final point = _parseCoordinates(query);
    if (point != null) return [point];

    // Text after a comma narrows by region or country: "rome, italy".
    final parts = query.split(',').map(_fold).toList();
    final q = parts.first;
    if (q.isEmpty) return const [];
    final rest = parts.skip(1).where((s) => s.isNotEmpty).toList();

    final exact = <Place>[], prefix = <Place>[], inner = <Place>[];
    for (final city in _cities) {
      if (rest.isNotEmpty) {
        final name = _fold(city.place.name);
        final region = name.substring(name.indexOf(',') + 1);
        if (!rest.every(region.contains)) continue;
      }
      if (city.aliases.contains(q)) {
        exact.add(city.place);
      } else if (city.aliases.any((a) => a.startsWith(q))) {
        prefix.add(city.place);
      } else if (city.aliases.any((a) => a.contains(q))) {
        inner.add(city.place);
      }
    }
    return [...exact, ...prefix, ...inner].take(limit).toList();
  }

  Place? _parseCoordinates(String query) {
    final m = RegExp(r'^\s*(-?\d+(?:\.\d+)?)\s*[,\s]\s*(-?\d+(?:\.\d+)?)\s*$')
        .firstMatch(query);
    if (m == null) return null;
    final lat = double.parse(m[1]!), lon = double.parse(m[2]!);
    if (lat.abs() > 90 || lon.abs() > 180) return null;
    final near = nearest(lat, lon);
    return Place(
      name: near.km < 100 ? 'Near ${near.place.name}' : 'Custom location',
      latitude: lat,
      longitude: lon,
      timeZone: near.place.timeZone,
    );
  }

  ({Place place, double km}) nearest(double lat, double lon) {
    const rad = math.pi / 180;
    final sinLat = math.sin(lat * rad), cosLat = math.cos(lat * rad);
    var best = _cities.first.place;
    var bestCos = -2.0;
    for (final city in _cities) {
      final p = city.place;
      final cosDist = sinLat * math.sin(p.latitude! * rad) +
          cosLat *
              math.cos(p.latitude! * rad) *
              math.cos((p.longitude! - lon) * rad);
      if (cosDist > bestCos) {
        bestCos = cosDist;
        best = p;
      }
    }
    return (place: best, km: math.acos(bestCos.clamp(-1.0, 1.0)) * 6371);
  }

  static const _accented = 'àáâãäåāăąçćčďèéêëēėęěìíîïīįıłñńňòóôõöøōőŕřśşšșťțùúûüūůűųýÿźżžğ';
  static const _plain = 'aaaaaaaaacccdeeeeeeeeiiiiiiilnnnoooooooorrssssttuuuuuuuuyyzzzg';

  static String _fold(String s) {
    final out = StringBuffer();
    for (final ch in s.trim().toLowerCase().split('')) {
      final i = _accented.indexOf(ch);
      out.write(i < 0 ? ch : _plain[i]);
    }
    return out.toString();
  }
}

class PlaceService {
  Future<CityIndex>? _cities;

  Future<CityIndex> cities() => _cities ??= rootBundle
      .loadString('assets/geo/cities.tsv', cache: false)
      .then(CityIndex.parse);

  /// The device's location, asking for permission if needed.
  /// Throws [LocationUnavailable] if it cannot be determined.
  Future<Place> currentPlace() async {
    final Position position;
    try {
      position = await _position();
    } on LocationUnavailable {
      rethrow;
    } catch (_) {
      throw const LocationUnavailable('Could not determine your location.');
    }

    final near =
        (await cities()).nearest(position.latitude, position.longitude);
    return Place(
      name: near.km < 100 ? near.place.name : 'My location',
      latitude: position.latitude,
      longitude: position.longitude,
      // timeZone stays null: the device already knows its own zone, which is
      // more reliable than the nearest city's when close to a border.
    );
  }

  Future<Position> _position() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const LocationUnavailable('Location is turned off on this device.');
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.deniedForever) {
      throw const LocationUnavailable(
          'Location permission is blocked. Allow it in system settings.');
    }
    if (permission == LocationPermission.denied) {
      throw const LocationUnavailable('Location permission was denied.');
    }
    try {
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.low,
          timeLimit: Duration(seconds: 15),
        ),
      );
    } catch (_) {
      // Indoors or offline a fresh fix can time out; an older one will do.
      final last = await Geolocator.getLastKnownPosition();
      if (last == null) rethrow;
      return last;
    }
  }
}

final placeServiceProvider = Provider<PlaceService>((_) => PlaceService());
