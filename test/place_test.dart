import 'dart:async';
import 'dart:io';

import 'package:astro_portable/models/body_position.dart';
import 'package:astro_portable/models/house_cusps.dart';
import 'package:astro_portable/models/place.dart';
import 'package:astro_portable/providers/chart_provider.dart';
import 'package:astro_portable/screens/home_screen.dart';
import 'package:astro_portable/services/ephemeris_service.dart';
import 'package:astro_portable/services/place_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

/// Records the instants the chart is computed for; needs no native library.
class _FakeEphemeris implements EphemerisService {
  final computed = <DateTime>[];
  final List<BodyPosition> positions;
  _FakeEphemeris([this.positions = const []]);

  @override
  List<BodyPosition> computeAll(DateTime utcTime, Iterable<String> bodyIds) {
    computed.add(utcTime);
    return positions;
  }

  // Equal houses from an Ascendant equal to the longitude of the place.
  @override
  HouseCusps computeHouses(DateTime utcTime, double lat, double lon) =>
      HouseCusps(
        cusps: [for (var i = 0; i < 12; i++) (lon + i * 30) % 360],
        ascendant: lon,
        midheaven: (lon + 270) % 360,
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakePlaces extends PlaceService {
  final CityIndex index;
  final Future<Place> Function() locate;
  _FakePlaces(this.index, this.locate);

  @override
  Future<CityIndex> cities() async => index;

  @override
  Future<Place> currentPlace() => locate();
}

void main() {
  tz_data.initializeTimeZones();
  final cities =
      CityIndex.parse(File('assets/geo/cities.tsv').readAsStringSync());
  const milan = Place(name: 'Milan, Italy', latitude: 45.46, longitude: 9.19);

  group('city index', () {
    test('every city has a known time zone', () {
      for (final zone in cities.places.map((p) => p.timeZone!).toSet()) {
        expect(() => tz.getLocation(zone), returnsNormally, reason: zone);
      }
    });

    test('finds cities by local name, accents and country', () {
      expect(cities.search('Roma').first.name, 'Rome, Italy');
      expect(cities.search('são paulo').first.name, 'São Paulo, Brazil');
      expect(cities.search('rome, united states').first.timeZone,
          'America/New_York');
      expect(cities.search('zzzzqq'), isEmpty);
      expect(cities.search(' '), isEmpty);
    });

    test('accepts coordinates and rejects impossible ones', () {
      final p = cities.search('41.9, 12.5').single;
      expect((p.latitude, p.longitude), (41.9, 12.5));
      expect(p.timeZone, 'Europe/Rome');
      expect(cities.search('95, 12'), isEmpty);
    });
  });

  group('wall clock to UTC', () {
    final rome = cities.search('Roma').first;

    test('follows daylight saving, including historical rules', () {
      expect(rome.toUtc(DateTime.utc(2026, 1, 15, 12)),
          DateTime.utc(2026, 1, 15, 11));
      expect(rome.toUtc(DateTime.utc(2026, 7, 15, 12)),
          DateTime.utc(2026, 7, 15, 10));
      // Italy had no daylight saving in 1960.
      expect(rome.toUtc(DateTime.utc(1960, 7, 15, 12)),
          DateTime.utc(1960, 7, 15, 11));
    });

    test('round-trips', () {
      final utc = DateTime.utc(1985, 5, 3, 22, 40);
      expect(rome.toUtc(rome.toLocal(utc)), utc);
      expect(Place.device.toUtc(Place.device.toLocal(utc)), utc);
    });
  });

  group('chart', () {
    test('defaults to the current place without moving the time', () async {
      final notifier =
          ChartNotifier(_FakeEphemeris(), _FakePlaces(cities, () async => milan));
      final before = notifier.state.utcTime;
      await pumpEventQueue();
      expect(notifier.state.place, milan);
      expect(notifier.state.houses?.ascendant, milan.longitude);
      expect(notifier.state.utcTime, before);
    });

    test('a late location fix does not replace a chosen place', () async {
      final fix = Completer<Place>();
      final notifier =
          ChartNotifier(_FakeEphemeris(), _FakePlaces(cities, () => fix.future));
      final tokyo = cities.search('Tokyo').first;
      notifier.setChart(DateTime.utc(2000, 1, 1, 12), tokyo);
      fix.complete(milan);
      await pumpEventQueue();
      expect(notifier.state.place, tokyo);
    });

    test('Now returns to the current time and place', () async {
      final notifier =
          ChartNotifier(_FakeEphemeris(), _FakePlaces(cities, () async => milan));
      await pumpEventQueue();
      notifier.setChart(DateTime.utc(2000), cities.search('Tokyo').first);
      final done = notifier.resetToNow();
      // Immediately, without waiting for a new fix.
      expect(notifier.state.place, milan);
      expect(DateTime.now().difference(notifier.state.utcTime).inSeconds.abs(),
          lessThan(5));
      await done;
      await pumpEventQueue();
      expect(notifier.state.houses?.ascendant, milan.longitude);
    });

    test('Now reports a missing location and keeps the place', () async {
      final notifier = ChartNotifier(
          _FakeEphemeris(),
          _FakePlaces(
              cities, () async => throw const LocationUnavailable('off')));
      final tokyo = cities.search('Tokyo').first;
      notifier.setChart(DateTime.utc(2000), tokyo);
      await expectLater(
          notifier.resetToNow(), throwsA(isA<LocationUnavailable>()));
      expect(notifier.state.place, tokyo);
      expect(notifier.state.utcTime.year, DateTime.now().toUtc().year);
    });

    test('keeps the device time zone when location is unavailable', () async {
      final notifier = ChartNotifier(
          _FakeEphemeris(),
          _FakePlaces(
              cities, () async => throw const LocationUnavailable('off')));
      await pumpEventQueue();
      expect(notifier.state.place, Place.device);
      expect(notifier.state.houses, isNull);
    });

    test('houses disappear when the place has no coordinates', () async {
      final notifier =
          ChartNotifier(_FakeEphemeris(), _FakePlaces(cities, () async => milan));
      await pumpEventQueue();
      notifier.setChart(DateTime.utc(2000), Place.device);
      await pumpEventQueue();
      expect(notifier.state.houses, isNull);
    });

    test('bodies clustered around 0° Aries stay near it', () async {
      BodyPosition at(String id, double lon) => BodyPosition(
          bodyId: id, longitude: lon, latitude: 0, distance: 1,
          speedLon: 1, isRetrograde: false);
      final notifier = ChartNotifier(
          _FakeEphemeris([at('sun', 358), at('moon', 2)]),
          _FakePlaces(cities, () async => milan));
      await pumpEventQueue();
      expect(notifier.state.positions.map((p) => p.displayLongitude),
          [356, 4]);
    });
  });

  test('house middles and longitudes wrap at 360°', () {
    final houses = HouseCusps(
        cusps: [for (var i = 0; i < 12; i++) (350.0 + i * 30) % 360],
        ascendant: 350, midheaven: 260);
    expect(houses.middleOf(0), 5);
    expect(formatLongitude(132.575), "12°34' Leo");
    expect(formatLongitude(359.999), "29°59' Pis");
  });

  testWidgets('choosing a place, date and time recomputes the chart',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625; // Pixel 7
    addTearDown(tester.view.reset);
    final ephemeris = _FakeEphemeris();
    final places = _FakePlaces(cities, () async => milan);
    late ChartNotifier notifier;
    await tester.pumpWidget(ProviderScope(
      overrides: [
        placeServiceProvider.overrideWithValue(places),
        chartProvider
            .overrideWith((_) => notifier = ChartNotifier(ephemeris, places)),
      ],
      child: const MaterialApp(home: HomeScreen()),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Milan, Italy'), findsOneWidget);
    expect(find.textContaining("Asc 9°11' Ari"), findsOneWidget);
    notifier.setChart(DateTime.utc(2026, 7, 15, 14, 30), milan);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Set'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Place'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'tokyo');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tokyo, Japan'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Date'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('20'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Local time'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.keyboard_outlined));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '09');
    await tester.enterText(find.byType(TextField).last, '05');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();

    // 09:05 in Tokyo is 00:05 UTC.
    expect(ephemeris.computed.last, DateTime.utc(2026, 7, 20, 0, 5));
    expect(find.text('Tokyo, Japan'), findsOneWidget);
    expect(find.textContaining('20 Jul 2026  09:05'), findsOneWidget);

    await tester.tap(find.text('Now'));
    await tester.pumpAndSettle();
    expect(find.text('Milan, Italy'), findsOneWidget);
  });
}
