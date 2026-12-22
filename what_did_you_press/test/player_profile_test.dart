import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:what_did_you_press/core/player_profile.dart';
import 'package:what_did_you_press/services/game_protocol.dart';

void main() {
  testWidgets('a profile thumbnail fits one session message and round trips', (
    tester,
  ) async {
    final original = base64Encode(
      File('assets/icon/icon.png').readAsBytesSync(),
    );
    final profile = await tester.runAsync(
      () => PlayerProfile.create('João', original),
    );
    expect(profile!.photo, isNotNull);
    final text = GameMessage(
      session: 'room',
      type: 'command',
      revision: 0,
      payload: {'command': 'profile', ...profile.toJson()},
    ).encode();
    final peer = PlayerProfile.parse(GameMessage.decode(text, 'room').payload);
    expect(peer!.name, 'João');
    expect(peer.photo, profile.photo);
  });

  test('missing or malformed photo keeps the name', () {
    for (final photo in [null, 'invalid!']) {
      final profile = PlayerProfile.parse({'name': 'Ana', 'photo': photo});
      expect(profile!.name, 'Ana');
      expect(profile.photo, isNull);
    }
  });
}
