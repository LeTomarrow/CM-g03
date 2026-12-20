import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:what_did_you_press/core/geo.dart';
import 'package:what_did_you_press/core/nearby_alert_rules.dart';
import 'package:what_did_you_press/services/bomb_service.dart';
import 'package:flutter/foundation.dart';

// The nearby query covers [nearbyRadiusMeters] around the point it was made
// at. Re-querying every [_requeryMeters] keeps [_exitRadius] fully covered:
// 2750 + 250 = 3000.
const double _enterRadius = 2500;
const double _exitRadius = 2750;
const double _requeryMeters = 250;

const _prefNear = 'alerts.near';
const _prefLastNotified = 'alerts.lastNotified';
const _channelId = 'nearby_bombs';

class NearbyAlertService {
  NearbyAlertService(this._bombs, {this.onOpenWorld});

  final BombService _bombs;
  //Called when the player taps the notification
  final VoidCallback? onOpenWorld;
  final _notifications = FlutterLocalNotificationsPlugin();

  StreamSubscription<Position>? _positionSub;
  StreamSubscription<List<Bomb>>? _bombSub;
  Timer? _expiryTimer;
  AppLifecycleListener? _lifecycle;
  SharedPreferences? _prefs;
  NearbyEdgeDetector _detector = NearbyEdgeDetector();

  Position? _position;
  Position? _queriedAt;
  List<Bomb> _observed = const [];
  bool _inForeground = true;
  bool _started = false;

  // Asks, in order, for notifications, location and background location.
  // Returns true only if everything needed was granted.
  static Future<bool> requestPermissions() async {
    final android = FlutterLocalNotificationsPlugin()
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await android?.requestNotificationsPermission();
    final ios = FlutterLocalNotificationsPlugin()
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    await ios?.requestPermissions(alert: true, sound: true);

    if (!await Geolocator.isLocationServiceEnabled()) return false;
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    // Background access must be asked for separately, after "while in use".
    if (permission == LocationPermission.whileInUse) {
      permission = await Geolocator.requestPermission();
    }
    return permission == LocationPermission.always;
  }

  Future<void> start() async {
    if (_started) return;

    _started = true;
    final prefs = _prefs = await SharedPreferences.getInstance();
    final last = prefs.getInt(_prefLastNotified);
    
    _detector = NearbyEdgeDetector(
      near: prefs.getBool(_prefNear) ?? false,
      lastNotified: last == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(last),
    );
    
    await _initNotifications();
    _lifecycle = AppLifecycleListener(
      onStateChange: (s) => _inForeground = s == AppLifecycleState.resumed,
    );
   
    _positionSub = Geolocator.getPositionStream(
      locationSettings: _locationSettings(),
    ).listen(_onPosition, onError: (Object _) {});
   
    // Bombs expiring change no document, so re-check on a timer.
    _expiryTimer = Timer.periodic(
      const Duration(minutes: 1),
      (_) => _evaluate(),
    );
  }

  LocationSettings _locationSettings() {
    if (defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: LocationAccuracy.medium,
        distanceFilter: 50,
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: 'WDYP',
          notificationText: 'À procura de bombas por perto…',
          enableWakeLock: true,
          setOngoing: true,
        ),
      );
    }
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return AppleSettings(
        accuracy: LocationAccuracy.medium,
        distanceFilter: 50,
        allowBackgroundLocationUpdates: true,
        showBackgroundLocationIndicator: true,
        pauseLocationUpdatesAutomatically: false,
      );
    }
    return const LocationSettings(
      accuracy: LocationAccuracy.medium,
      distanceFilter: 50,
    );
  }

  void _onPosition(Position position) {
    _position = position;
    
    final queried = _queriedAt;
    final moved = queried == null ||
        distanceMeters(queried.latitude, queried.longitude,
                position.latitude, position.longitude) >=
            _requeryMeters;
    
    if (moved) {
      _queriedAt = position;
      _bombSub?.cancel();
      _bombSub = _bombs
          .watchNearbyBombs(position.latitude, position.longitude)
          .listen((bombs) {
            _observed = bombs;
            _evaluate();
          }, onError: (Object _) {});
    }
    _evaluate();
  }

  void _evaluate() {
    final pos = _position;
    if (pos == null) return;
    
    final now = DateTime.now();
    final uid = _bombs.uid;
    
    var enter = 0, exit = 0;
    for (final bomb in _observed) {
      if (!bomb.isLive(now) || bomb.plantedBy == uid) continue;
      final d = bomb.distanceTo(pos.latitude, pos.longitude);
      if (d <= _exitRadius) exit++;
      if (d <= _enterRadius) enter++;
    }
    
    final notify = _detector.update(enterCount: enter, exitCount: exit, now: now);
    _persist();
    // In the app the radar already shows them; still track the state so
    // minimising right after does not fire a stale alert.
    if (notify && !_inForeground) unawaited(_show(enter));
  }

  void _persist() {
    _prefs?.setBool(_prefNear, _detector.near);
    final last = _detector.lastNotified;
    if (last != null) {
      _prefs?.setInt(_prefLastNotified, last.millisecondsSinceEpoch);
    }
  }

  Future<void> _initNotifications() async {
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestSoundPermission: false,
        requestBadgePermission: false,
      ),
    );
    await _notifications.initialize(
      settings,
      onDidReceiveNotificationResponse: (_) => onOpenWorld?.call(),
    );
  }

  Future<void> _show(int count) {
    return _notifications.show(
      1, // fixed id: a new alert replaces the previous one
      'Bombas por perto!',
      count == 1
          ? 'Há 1 bomba a menos de 2,5 km.'
          : 'Há $count bombas a menos de 2,5 km.',
      const NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          'Bombas por perto',
          channelDescription: 'Avisa quando aparecem bombas perto de ti',
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
      ),
    );
  }

  Future<void> stop() async {
    _started = false;
    await _positionSub?.cancel();
    await _bombSub?.cancel();
    _expiryTimer?.cancel();
    _lifecycle?.dispose();
    _positionSub = _bombSub = null;
    _expiryTimer = null;
    _lifecycle = null;
    _queriedAt = _position = null;
  }
}