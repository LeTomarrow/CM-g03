import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:what_did_you_press/services/location_service.dart';

Position _at(double lat) => Position(
  latitude: lat,
  longitude: 0,
  timestamp: DateTime(2026),
  accuracy: 5,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
);

void main() {
  late List<LocationSettings> opened;
  late StreamController<Position> source;
  late LocationService service;

  setUp(() {
    opened = [];
    source = StreamController<Position>.broadcast();
    service = LocationService(
      open: (settings) {
        opened.add(settings);
        return source.stream;
      },
    );
  });

  test('a precise watcher reopens the stream with its settings', () {
    final alerts = service.watch((_) {}, background: true);
    expect(opened.single.distanceFilter, 50);

    final world = service.watch((_) {}, precise: true);
    expect(opened.length, 2);
    expect(opened.last.accuracy, LocationAccuracy.high);
    expect(opened.last.distanceFilter, 5);

    world.cancel();
    expect(opened.length, 3);
    expect(opened.last.distanceFilter, 50);
    alerts.cancel();
  });

  test('a late watcher gets the last known fix right away', () async {
    final first = service.watch((_) {});
    source.add(_at(1));
    await Future<void>.delayed(Duration.zero);

    final seen = <Position>[];
    service.watch(seen.add, precise: true);
    await Future<void>.delayed(Duration.zero);
    expect(seen.single.latitude, 1);
    first.cancel();
  });

  test('a one-off fix reaches every watcher', () {
    final a = <Position>[], b = <Position>[];
    service.watch(a.add);
    service.watch(b.add, precise: true);
    service.report(_at(2));
    expect(a.single.latitude, 2);
    expect(b.single.latitude, 2);
  });
}
