import 'dart:async';

import 'package:what_did_you_press/core/player_profile.dart';
import 'package:flutter/material.dart';
import 'package:what_did_you_press/core/game_models.dart';
import 'package:what_did_you_press/features/game/bomb_engine.dart';
import 'package:what_did_you_press/services/room_service.dart';

/// The live connection to the partner, passed from the lobby to the game, to
/// the result and back to the lobby. Exactly one of them owns it, and closes
/// it on disposal unless it was handed over before.
class PeerSession {
  PeerSession({
    required this.service,
    required this.roomId,
    required this.role,
    this.localProfile,
    this.remoteProfile,
    this.world = false,
    this.onFinished,
  });

  final RoomService service;
  final String roomId;
  final PlayerRole role;
  final PlayerProfile? localProfile, remoteProfile;

  /// Played on an open-world bomb, which cannot be played again.
  final bool world;

  /// Reports the result of an open-world bomb.
  final void Function(BombEngineStatus result)? onFinished;

  int _owner = 0;

  /// Takes ownership; the previous owner no longer closes the connection.
  int take() => ++_owner;

  /// Closes the connection if [owner] still holds it.
  void release(int owner) {
    if (owner == _owner) unawaited(service.close());
  }

  bool get canRematch => !world && service.canRematch;

  /// [canRematch] over time: it turns false for good when the partner leaves.
  Stream<bool> watchRematch() async* {
    if (!canRematch) {
      yield false;
      return;
    }
    try {
      await for (final _ in service.watchRoom(roomId)) {
        yield canRematch;
      }
    } catch (_) {
      // The session failed; the stream ends with the last value below.
    }
    yield false;
  }
}

/// Owns [session] while [child] is on screen.
class PeerSessionOwner extends StatefulWidget {
  const PeerSessionOwner({
    super.key,
    required this.session,
    required this.child,
  });

  final PeerSession session;
  final Widget child;

  @override
  State<PeerSessionOwner> createState() => _PeerSessionOwnerState();
}

class _PeerSessionOwnerState extends State<PeerSessionOwner> {
  late final int _owner = widget.session.take();

  @override
  void initState() {
    super.initState();
    _owner; // Take ownership now, not on first use.
  }

  @override
  void dispose() {
    widget.session.release(_owner);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Builds for whether the partner is still there for another game.
class RematchBuilder extends StatefulWidget {
  const RematchBuilder({
    super.key,
    required this.session,
    required this.builder,
  });

  final PeerSession? session;
  final Widget Function(BuildContext context, bool available) builder;

  @override
  State<RematchBuilder> createState() => _RematchBuilderState();
}

class _RematchBuilderState extends State<RematchBuilder> {
  late final Stream<bool>? _available = widget.session?.watchRematch();

  @override
  Widget build(BuildContext context) => StreamBuilder<bool>(
    stream: _available,
    initialData: widget.session?.canRematch ?? false,
    builder: (context, snapshot) =>
        widget.builder(context, snapshot.data ?? false),
  );
}
