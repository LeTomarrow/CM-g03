import 'dart:convert';

/// Small versioned protocol carried only by a reliable, ordered DataChannel.
/// Only the host publishes state; guests request actions and acknowledge start.
class RoomMessage {
  const RoomMessage(
    this.session,
    this.type,
    this.revision,
    this.hostRole, {
    this.locked = false,
  });

  final String session;
  final String type;
  final int revision;
  final String hostRole;

  /// Host-only roles (e.g. the operator of an open-world bomb). Optional on
  /// the wire, so older peers simply ignore it.
  final bool locked;

  static const types = {
    'hello',
    'state',
    'swap',
    'prepare',
    'ack',
    'start',
    'closed',
    'rematch',
  };

  String encode() => jsonEncode({
    'version': 1,
    'session': session,
    'type': type,
    'revision': revision,
    'hostRole': hostRole,
    if (locked) 'locked': true,
  });

  static RoomMessage decode(String text, String session) {
    if (text.length > 2048) throw const FormatException('Message too large');
    final data = jsonDecode(text);
    if (data is! Map ||
        data['version'] != 1 ||
        data['session'] != session ||
        !types.contains(data['type']) ||
        data['revision'] is! int ||
        data['revision'] < 0 ||
        !{'defuser', 'manual'}.contains(data['hostRole'])) {
      throw const FormatException('Invalid room message');
    }
    return RoomMessage(
      session,
      data['type'],
      data['revision'],
      data['hostRole'],
      locked: data['locked'] == true,
    );
  }
}

/// The only mutable lobby state. Firestore never stores these game decisions.
class RoomProtocol {
  RoomProtocol({required this.session, required this.isHost});

  final String session;
  final bool isHost;
  int revision = 0;
  String hostRole = 'defuser';
  String phase = 'waiting';

  /// Set by the host before connecting; guests learn it from host state.
  bool locked = false;

  /// The guest asked to swap roles and the host has not answered yet.
  bool swapRequested = false;

  /// Guest only: the host answered the last request without swapping.
  bool swapDeclined = false;

  /// Host only: the guest already left the finished game for the lobby.
  bool _guestReturned = false;

  RoomMessage message(String type) =>
      RoomMessage(session, type, revision, hostRole, locked: locked);

  void connected() {
    if (phase == 'waiting') phase = 'ready';
  }

  void swap() {
    if (!isHost || locked || !{'waiting', 'ready', 'rematch'}.contains(phase)) {
      throw StateError('Roles cannot change now');
    }
    hostRole = hostRole == 'defuser' ? 'manual' : 'defuser';
    revision++;
    swapRequested = false;
  }

  /// Guest: asks the host to swap. The host answers with its state.
  void requestSwap() {
    if (isHost || locked || swapRequested || phase != 'ready') {
      throw StateError('Roles cannot be requested now');
    }
    swapRequested = true;
    swapDeclined = false;
  }

  /// Host: keeps a request for the player to answer. Returns false when it
  /// must be answered right away with the unchanged state.
  bool receiveSwapRequest(int requestRevision) {
    if (!isHost || locked || phase != 'ready' || requestRevision != revision) {
      return false;
    }
    swapRequested = true;
    return true;
  }

  void prepare() {
    if (!isHost || phase != 'ready') throw StateError('Room is not ready');
    phase = 'starting';
    revision++;
    swapRequested = false;
  }

  void abortStart() {
    if (!isHost || phase != 'starting') return;
    phase = 'ready';
    revision++;
  }

  /// This player left a finished game for the lobby, on the same connection.
  /// The host becomes ready when both are back; the guest learns it by state.
  void rematch() {
    if (phase != 'playing') throw StateError('No finished game');
    phase = 'rematch';
    swapRequested = false;
    swapDeclined = false;
    _tryReady();
  }

  /// Host only: the guest announced its return, maybe before the host's own.
  /// Returns whether the room became ready.
  bool guestReturned() {
    if (!isHost || !{'playing', 'rematch'}.contains(phase)) return false;
    _guestReturned = true;
    return _tryReady();
  }

  bool _tryReady() {
    if (!isHost || phase != 'rematch' || !_guestReturned) return false;
    _guestReturned = false;
    phase = 'ready';
    revision++;
    return true;
  }

  /// Guests accept only newer host state. A start must match the prepared state.
  bool apply(RoomMessage message) {
    if (isHost || message.session != session) return false;
    if (message.type == 'closed') {
      phase = 'closed';
      return true;
    }
    if (message.type == 'start') {
      if (phase != 'starting' ||
          message.revision != revision ||
          message.hostRole != hostRole) {
        return false;
      }
      phase = 'playing';
      return true;
    }
    if (!{'state', 'prepare'}.contains(message.type) ||
        message.revision < revision ||
        phase == 'playing' ||
        phase == 'closed') {
      return false;
    }
    // Replaying a state must never undo a prepare at the same revision.
    if (phase == 'starting' &&
        message.type == 'state' &&
        message.revision == revision) {
      return false;
    }
    // Any host state answers a pending request; an unchanged one declines it.
    swapDeclined =
        swapRequested &&
        message.type == 'state' &&
        message.revision == revision;
    swapRequested = false;
    revision = message.revision;
    hostRole = message.hostRole;
    locked = message.locked;
    phase = message.type == 'prepare' ? 'starting' : 'ready';
    return true;
  }
}
