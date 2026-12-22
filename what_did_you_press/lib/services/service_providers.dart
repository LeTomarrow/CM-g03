import 'package:what_did_you_press/core/player_profile.dart';
import 'package:what_did_you_press/features/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:what_did_you_press/features/world/world.dart';
import 'package:what_did_you_press/services/bomb_service.dart';
import 'package:what_did_you_press/services/room_service.dart';
import 'package:what_did_you_press/services/location_service.dart';
import 'package:what_did_you_press/services/nearby_alert_service.dart';

/// Stateless Firestore access to open-world bombs; override in tests.
final bombServiceProvider = Provider<BombService>((ref) => BombService());

/// A RoomService is one disposable lobby session, so pages get a factory and
/// create a fresh service per room. Override in tests to inject fakes.
final roomServiceFactoryProvider = Provider<RoomService Function()>(
  (ref) =>
      () => RoomService(
        loadProfile: () async {
          final profile = await ref.read(profileProvider.future);
          return PlayerProfile.create(profile.name, profile.photoBase64);
        },
      ),
);

/// The app's single GPS stream, shared by the world page and the alerts.
final locationServiceProvider = Provider<LocationService>((ref) {
  final service = LocationService();
  ref.onDispose(service.dispose);
  return service;
});

/// Lets the alert service open the world page from outside the widget tree.
final navigatorKey = GlobalKey<NavigatorState>();

final nearbyAlertServiceProvider = Provider<NearbyAlertService>((ref) {
  final service = NearbyAlertService(
    ref.read(bombServiceProvider),
    ref.read(locationServiceProvider),
    onOpenWorld: () => navigatorKey.currentState?.push(
      MaterialPageRoute(builder: (_) => const WorldPage()),
    ),
  );
  ref.onDispose(service.stop);
  return service;
});
