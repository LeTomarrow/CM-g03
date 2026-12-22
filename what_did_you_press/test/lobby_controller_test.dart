import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:what_did_you_press/features/game/peer_session.dart';
import 'package:what_did_you_press/core/game_models.dart';
import 'package:what_did_you_press/features/game/bomb_engine.dart';
import 'package:what_did_you_press/features/lobby_controller.dart';
import 'package:what_did_you_press/services/bomb_service.dart';
import 'package:what_did_you_press/services/room_service.dart';
import 'package:what_did_you_press/services/service_providers.dart';

class _Rooms implements RoomService {
  @override
  bool muted = false;

  @override
  void setMuted(bool value) => muted = value;

  @override
  Object? get closeReason => null;

  _Rooms(this.uid);
  final String uid;
  final events = StreamController<Room?>.broadcast();
  int closes = 0;
  int starts = 0;
  bool canRematchNow = true;

  @override
  bool get canRematch => canRematchNow;
  @override
  RoomConnection rematch() {
    if (!canRematchNow) throw roomError('O outro jogador já saiu.');
    return const RoomConnection(roomId: '123456', code: '123456');
  }

  Room room(String status, {PlayerRole hostRole = PlayerRole.defuser}) => Room(
    id: '123456',
    code: '123456',
    hostUid: 'host',
    guestUid: 'guest',
    status: status,
    expiresAt: DateTime(2099),
    hostRole: hostRole,
  );

  @override
  bool rolesLocked = false;
  @override
  String get currentUserId => uid;
  @override
  Future<RoomConnection> createRoom() async =>
      const RoomConnection(roomId: '123456', code: '123456');
  @override
  Future<RoomConnection> joinRoom(String code) => createRoom();
  @override
  Stream<Room?> watchRoom(String id) => events.stream;
  @override
  Future<void> startGame(String id) async => starts++;
  @override
  Future<void> close() async => closes++;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Bombs implements BombService {
  final resolved = <BombOutcome>[];
  @override
  Future<void> resolveBomb(String bombId, BombOutcome outcome) async =>
      resolved.add(outcome);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _Rooms rooms;
  late _Bombs bombs;
  late ProviderContainer container;

  ProviderSubscription<LobbyState> listen(String? bombId) =>
      container.listen(lobbyControllerProvider(bombId), (_, _) {});

  setUp(() {
    rooms = _Rooms('host');
    bombs = _Bombs();
    container = ProviderContainer(
      overrides: [
        roomServiceFactoryProvider.overrideWithValue(() => rooms),
        bombServiceProvider.overrideWithValue(bombs),
      ],
    );
  });
  tearDown(() async {
    container.dispose();
    await rooms.events.close();
  });

  test('a remote closure resets the lobby with a notice', () async {
    final sub = listen(null);
    final controller = container.read(lobbyControllerProvider(null).notifier);
    await controller.connect(create: true);
    rooms.events.add(rooms.room('ready'));
    await Future<void>.delayed(Duration.zero);
    expect(sub.read().isHost, isTrue);
    expect(sub.read().canStart, isTrue);

    rooms.events.add(rooms.room('closed'));
    await Future<void>.delayed(Duration.zero);
    expect(sub.read().connection, isNull);
    expect(sub.read().room, isNull);
    expect(sub.read().closedNotice, contains('O outro jogador saiu'));
  });

  test(
    'starting hands the session to the game instead of closing it',
    () async {
      final sub = listen(null);
      final controller = container.read(lobbyControllerProvider(null).notifier);
      await controller.connect(create: true);
      rooms.events.add(rooms.room('playing', hostRole: PlayerRole.manual));
      await Future<void>.delayed(Duration.zero);
      expect(sub.read().startedRole, PlayerRole.manual);

      final session = controller.handOff();
      expect(session.service, same(rooms));
      final closesBefore = rooms.closes;
      sub.close();
      await container.pump();
      expect(rooms.closes, closesBefore);
    },
  );

  test('leaving a world-bomb lobby before starting re-arms the bomb', () async {
    final sub = listen('bomb_0');
    await Future<void>.delayed(Duration.zero);
    expect(rooms.rolesLocked, isTrue);
    expect(sub.read().connection, isNotNull);
    sub.close();
    await container.pump();
    expect(bombs.resolved, [BombOutcome.abandoned]);
  });

  test('a finished world game resolves the bomb by its result', () async {
    final sub = listen('bomb_0');
    await Future<void>.delayed(Duration.zero);
    rooms.events.add(rooms.room('playing'));
    await Future<void>.delayed(Duration.zero);
    final session = container
        .read(lobbyControllerProvider('bomb_0').notifier)
        .handOff();
    sub.close();
    await container.pump();
    expect(bombs.resolved, isEmpty);
    session.onFinished!(BombEngineStatus.abandoned);
    expect(bombs.resolved, [BombOutcome.abandoned]);
  });

  PeerSession finishedGame() =>
      PeerSession(service: rooms, roomId: '123456', role: PlayerRole.defuser);

  test('a finished game resumes in the lobby and can start again', () async {
    final session = finishedGame();
    final game = session.take();
    final sub = listen(null);
    final controller = container.read(lobbyControllerProvider(null).notifier);
    controller.resume(session);
    final closes = rooms.closes; // The unused fresh service (same fake).
    session.release(game);
    expect(rooms.closes, closes, reason: 'the lobby owns the connection now');

    rooms.events.add(rooms.room('rematch'));
    await Future<void>.delayed(Duration.zero);
    expect(sub.read().connection?.code, '123456');
    expect(sub.read().canStart, isFalse);
    rooms.events.add(rooms.room('ready'));
    await Future<void>.delayed(Duration.zero);
    expect(sub.read().canStart, isTrue);
    rooms.events.add(rooms.room('playing'));
    await Future<void>.delayed(Duration.zero);
    expect(controller.handOff().world, isFalse);
    sub.close();
    await container.pump();
    expect(rooms.closes, closes);
  });

  test('leaving a resumed lobby closes the connection', () async {
    final sub = listen(null);
    container
        .read(lobbyControllerProvider(null).notifier)
        .resume(finishedGame());
    final closes = rooms.closes;
    sub.close();
    await container.pump();
    expect(rooms.closes, closes + 1);
  });

  test('resuming after the partner left explains it', () async {
    final sub = listen(null);
    rooms.canRematchNow = false;
    container
        .read(lobbyControllerProvider(null).notifier)
        .resume(finishedGame());
    expect(sub.read().connection, isNull);
    expect(sub.read().closedNotice, contains('já saiu'));
  });

  test('the rematch offer ends when the partner leaves', () async {
    final offers = <bool>[];
    final sub = finishedGame().watchRematch().listen(offers.add);
    await Future<void>.delayed(Duration.zero);
    rooms.events.add(rooms.room('playing'));
    await Future<void>.delayed(Duration.zero);
    rooms.canRematchNow = false;
    rooms.events.add(rooms.room('closed'));
    rooms.events.addError(StateError('gone'));
    await Future<void>.delayed(Duration.zero);
    expect(offers.first, isTrue);
    expect(offers.last, isFalse);
    await sub.cancel();
  });

  test('a world bomb offers no rematch', () async {
    final session = PeerSession(
      service: rooms,
      roomId: '123456',
      role: PlayerRole.defuser,
      world: true,
    );
    expect(session.canRematch, isFalse);
    expect(await session.watchRematch().toList(), [false]);
  });
}
