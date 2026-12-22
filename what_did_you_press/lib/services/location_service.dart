import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

typedef PositionStreamFactory =
    Stream<Position> Function(LocationSettings settings);

/// The one GPS subscription of the app, shared by everyone who needs it.
///
/// On Android the geolocator plugin keeps a single position stream per
/// process: a second getPositionStream call gets the first stream back, with
/// the first caller's settings, and no replay of the last fix. So the world
/// page and the nearby alerts must not each open their own stream.
///
/// Each [watch] says what it needs; the stream is reopened with the strictest
/// settings asked for whenever that changes.
class LocationService {
  LocationService({PositionStreamFactory? open})
    : _open =
          open ??
          ((settings) => Geolocator.getPositionStream(locationSettings: settings));

  final PositionStreamFactory _open;
  final _watches = <LocationWatch>{};
  StreamSubscription<Position>? _subscription;
  LocationSettings? _settings;
  Position? _last;

  /// The latest fix from the shared stream, if any.
  Position? get last => _last;

  /// Follows the position. [precise] asks for high accuracy and small steps;
  /// [background] keeps updates coming while the app is not in front.
  /// A known fix is delivered right away. Call [LocationWatch.cancel] to stop.
  LocationWatch watch(
    void Function(Position position) onData, {
    void Function(Object error)? onError,
    bool precise = false,
    bool background = false,
  }) {
    final watch = LocationWatch._(this, onData, onError, precise, background);
    _watches.add(watch);
    _reconfigure();
    final last = _last;
    if (last != null) scheduleMicrotask(() => watch._deliver(last));
    return watch;
  }

  /// Shares a fix obtained outside the stream, such as a one-off request.
  void report(Position position) {
    _last = position;
    for (final watch in _watches.toList()) {
      watch._deliver(position);
    }
  }

  void _remove(LocationWatch watch) {
    if (_watches.remove(watch)) _reconfigure();
  }

  void _reconfigure() {
    if (_watches.isEmpty) {
      _subscription?.cancel();
      _subscription = null;
      _settings = null;
      return;
    }
    final settings = settingsFor(
      precise: _watches.any((w) => w.precise),
      background: _watches.any((w) => w.background),
    );
    if (_subscription != null && _sameSettings(settings, _settings!)) return;
    // Cancelling first lets the plugin drop its cached stream, so the next
    // call really opens one with the new settings.
    _subscription?.cancel();
    _settings = settings;
    _subscription = _open(settings).listen(report, onError: (Object error) {
      for (final watch in _watches.toList()) {
        watch._onError?.call(error);
      }
    });
  }

  static bool _sameSettings(LocationSettings a, LocationSettings b) =>
      a.runtimeType == b.runtimeType &&
      a.accuracy == b.accuracy &&
      a.distanceFilter == b.distanceFilter;

  @visibleForTesting
  static LocationSettings settingsFor({
    required bool precise,
    required bool background,
  }) {
    final accuracy = precise ? LocationAccuracy.high : LocationAccuracy.medium;
    final distanceFilter = precise ? 5 : 50;
    if (background && defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: accuracy,
        distanceFilter: distanceFilter,
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: 'WDYP',
          notificationText: 'À procura de bombas por perto…',
          enableWakeLock: true,
          setOngoing: true,
        ),
      );
    }
    if (background && defaultTargetPlatform == TargetPlatform.iOS) {
      return AppleSettings(
        accuracy: accuracy,
        distanceFilter: distanceFilter,
        allowBackgroundLocationUpdates: true,
        showBackgroundLocationIndicator: true,
        pauseLocationUpdatesAutomatically: false,
      );
    }
    return LocationSettings(accuracy: accuracy, distanceFilter: distanceFilter);
  }

  void dispose() {
    _watches.clear();
    _reconfigure();
  }
}

/// One listener of [LocationService]; see [LocationService.watch].
class LocationWatch {
  LocationWatch._(
    this._service,
    this._onData,
    this._onError,
    this.precise,
    this.background,
  );

  final LocationService _service;
  final void Function(Position position) _onData;
  final void Function(Object error)? _onError;
  final bool precise;
  final bool background;
  bool _cancelled = false;

  void _deliver(Position position) {
    if (!_cancelled) _onData(position);
  }

  void cancel() {
    _cancelled = true;
    _service._remove(this);
  }
}
