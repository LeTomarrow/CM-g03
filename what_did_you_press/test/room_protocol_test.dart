import 'package:flutter_test/flutter_test.dart';
import 'package:what_did_you_press/core/room_code.dart';
import 'package:what_did_you_press/services/room_protocol.dart';
import 'package:what_did_you_press/services/game_protocol.dart';

void main() {
  test('host owns roles; guest applies state and cannot swap locally', () {
    final host = RoomProtocol(session: 'abc', isHost: true);
    final guest = RoomProtocol(session: 'abc', isHost: false);
    host.swap();
    host.connected();
    expect(guest.apply(host.message('state')), isTrue);
    expect(guest.hostRole, 'manual');
    expect(() => guest.swap(), throwsStateError);
    expect(host.apply(guest.message('state')), isFalse);
    host.swap();
    guest.apply(host.message('state'));
    expect(guest.hostRole, 'defuser');
    expect(
      guest.apply(const RoomMessage('abc', 'state', 0, 'manual')),
      isFalse,
    );
  });

  test('start requires ready, matching prepare and frozen role/revision', () {
    final host = RoomProtocol(session: 'abc', isHost: true);
    final guest = RoomProtocol(session: 'abc', isHost: false);
    expect(() => host.prepare(), throwsStateError);
    host.connected();
    host.prepare();
    expect(guest.apply(host.message('start')), isFalse);
    guest.apply(host.message('prepare'));
    expect(() => host.swap(), throwsStateError);
    expect(guest.apply(host.message('state')), isFalse);
    expect(
      guest.apply(RoomMessage('abc', 'start', host.revision, 'manual')),
      isFalse,
    );
    expect(guest.apply(host.message('start')), isTrue);
    expect(guest.phase, 'playing');
    expect(guest.apply(host.message('start')), isFalse);
  });

  test('aborted start unlocks roles with a newer host state', () {
    final host = RoomProtocol(session: 'abc', isHost: true)..connected();
    final guest = RoomProtocol(session: 'abc', isHost: false);
    host.prepare();
    guest.apply(host.message('prepare'));
    host.abortStart();
    guest.apply(host.message('state'));
    expect(guest.phase, 'ready');
    host.swap();
    guest.apply(host.message('state'));
    expect(guest.hostRole, host.hostRole);
  });

  test(
    'protocol rejects malformed, wrong-session and unsupported messages',
    () {
      const message = RoomMessage('abc', 'state', 3, 'manual');
      expect(RoomMessage.decode(message.encode(), 'abc').revision, 3);
      expect(
        () => RoomMessage.decode(message.encode(), 'other'),
        throwsFormatException,
      );
      expect(() => RoomMessage.decode('{}', 'abc'), throwsFormatException);
      expect(
        () => RoomMessage.decode('not json', 'abc'),
        throwsFormatException,
      );
      expect(
        () => RoomMessage.decode(
          const RoomMessage('abc', 'hack', 0, 'defuser').encode(),
          'abc',
        ),
        throwsFormatException,
      );
    },
  );

  test('locked roles reach the guest and block host swaps', () {
    final host = RoomProtocol(session: 'abc', isHost: true)..locked = true;
    final guest = RoomProtocol(session: 'abc', isHost: false);
    host.connected();
    expect(() => host.swap(), throwsStateError);
    final wire = RoomMessage.decode(host.message('state').encode(), 'abc');
    expect(guest.apply(wire), isTrue);
    expect(guest.locked, isTrue);
    expect(guest.hostRole, 'defuser');
  });

  test('game messages are session-bound and carry a typed payload', () {
    const message = GameMessage(
      session: 'abc',
      type: 'snapshot',
      revision: 4,
      payload: {'timeLeftMs': 12000, 'strikes': 1},
    );
    final decoded = GameMessage.decode(message.encode(), 'abc');
    expect(decoded.revision, 4);
    expect(decoded.payload['strikes'], 1);
    expect(
      () => GameMessage.decode(message.encode(), 'other'),
      throwsFormatException,
    );
  });

  group('rematch', () {
    RoomProtocol playing({required bool host}) =>
        RoomProtocol(session: 'a' * 32, isHost: host)..phase = 'playing';

    void deliverState(RoomProtocol host, RoomProtocol guest) {
      final wire = host.message('state').encode();
      expect(guest.apply(RoomMessage.decode(wire, 'a' * 32)), isTrue);
    }

    test('is ready once both are back, whoever returns first', () {
      for (final hostFirst in [true, false]) {
        final host = playing(host: true);
        final guest = playing(host: false);
        if (hostFirst) host.rematch();
        guest.rematch();
        expect(host.guestReturned(), hostFirst);
        if (!hostFirst) {
          expect(host.phase, 'playing');
          host.rematch();
        }
        expect(host.phase, 'ready');
        deliverState(host, guest);
        expect(guest.phase, 'ready');
        host.swap();
        host.prepare();
        guest.apply(host.message('prepare'));
        expect(guest.phase, 'starting');
        expect(guest.hostRole, 'manual');
      }
    });

    test('needs a fresh return for every game', () {
      final host = playing(host: true);
      host.guestReturned();
      host.rematch();
      host.phase = 'playing';
      host.rematch();
      expect(host.phase, 'rematch');
    });

    test('is refused outside a game', () {
      final host = RoomProtocol(session: 'a' * 32, isHost: true)..connected();
      expect(host.rematch, throwsStateError);
      expect(host.guestReturned(), isFalse);
      expect(host.phase, 'ready');
    });
  });

  test('room QR codes carry exactly one six-digit code', () {
    expect(parseRoomQr(roomQrData('123456')), '123456');
    expect(parseRoomQr('123456'), '123456');
    for (final other in [null, '', '12345', '1234567', 'https://x/123456']) {
      expect(parseRoomQr(other), isNull);
    }
  });

  group('a guest swap request', () {
    late RoomProtocol host;
    late RoomProtocol guest;
    setUp(() {
      host = RoomProtocol(session: 'abc', isHost: true)..connected();
      guest = RoomProtocol(session: 'abc', isHost: false)..connected();
      guest.requestSwap();
    });

    test('changes nothing until the host accepts', () {
      expect(host.receiveSwapRequest(guest.revision), isTrue);
      expect(host.hostRole, 'defuser');
      expect(guest.requestSwap, throwsStateError);
      host.swap();
      guest.apply(host.message('state'));
      expect(guest.hostRole, 'manual');
      expect(host.swapRequested || guest.swapRequested, isFalse);
      expect(guest.swapDeclined, isFalse);
    });

    test('is declined by an unchanged state and can be repeated', () {
      host.receiveSwapRequest(guest.revision);
      guest.apply(host.message('state'));
      expect(guest.hostRole, 'defuser');
      expect(guest.swapRequested, isFalse);
      expect(guest.swapDeclined, isTrue);
      guest.requestSwap();
      expect(guest.swapDeclined, isFalse);
    });

    test('is dropped when stale, locked or when the game starts', () {
      expect(host.receiveSwapRequest(guest.revision + 1), isFalse);
      host.locked = true;
      expect(host.receiveSwapRequest(guest.revision), isFalse);
      host.locked = false;
      host.receiveSwapRequest(guest.revision);
      host.prepare();
      guest.apply(host.message('prepare'));
      expect(host.swapRequested || guest.swapRequested, isFalse);
      expect(guest.swapDeclined, isFalse);
    });
  });
}
