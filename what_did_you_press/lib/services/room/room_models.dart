import 'package:what_did_you_press/core/player_profile.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:what_did_you_press/core/game_models.dart';

class RoomConnection {
  const RoomConnection({required this.roomId, required this.code});
  final String roomId;
  final String code;
}

/// Local state derived from signaling membership and peer protocol messages.
class Room {
  const Room({
    required this.id,
    required this.code,
    required this.hostUid,
    required this.guestUid,
    required this.status,
    required this.expiresAt,
    required this.hostRole,
    this.localProfile,
    this.remoteProfile,
    this.rolesLocked = false,
    this.swapRequested = false,
    this.swapDeclined = false,
  });
  final String id;
  final String code;
  final String hostUid;
  final String? guestUid;
  final String status;
  final DateTime expiresAt;
  final PlayerRole hostRole;
  final PlayerProfile? localProfile, remoteProfile;

  /// The host keeps its role, as the operator of an open-world bomb.
  final bool rolesLocked;

  /// The guest's request to swap roles waits for the host's answer.
  final bool swapRequested;

  /// The host declined this guest's last request.
  final bool swapDeclined;

  PlayerRole roleFor(String uid) {
    if (uid == hostUid) return hostRole;
    if (uid == guestUid) return hostRole.partner;
    throw StateError('Player is not a room member');
  }
}

/// Expected room failure; the lobby shows its message to the player.
FirebaseException roomError(String message) => FirebaseException(
  plugin: 'room',
  code: 'failed-precondition',
  message: message,
);
