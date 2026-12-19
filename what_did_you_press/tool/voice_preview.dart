import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:what_did_you_press/core/app_theme.dart';
import 'package:what_did_you_press/core/manual_data.dart';
import 'package:what_did_you_press/features/game/bomb.dart';
import 'package:what_did_you_press/features/game/game_controller.dart';
import 'package:what_did_you_press/features/game/game_state.dart';
import 'package:what_did_you_press/features/game/silence_challenge.dart';
import 'package:what_did_you_press/features/manual/manual.dart';
import 'package:what_did_you_press/services/game_protocol.dart';
import 'package:what_did_you_press/services/game_transport.dart';

void main() =>
    runApp(voicePreview(manual: const bool.fromEnvironment('MANUAL')));

Widget voicePreview({required bool manual}) => ProviderScope(
  overrides: [
    gameControllerProvider.overrideWith(() => _PreviewController(manual)),
  ],
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.darkTheme,
    home: manual
        ? const ManualPage(transport: _OfflineLink())
        : const BombPage(),
  ),
);

/// Mark the round started to avoid launching an engine or recording results.
class _PreviewController extends GameController {
  _PreviewController(this.manual);
  final bool manual;

  @override
  GameState build() {
    final initial = super.build().copyWith(started: true);
    if (manual) {
      return initial.copyWith(activeHack: HackType.communications.name);
    }
    final timer = Timer.periodic(SilenceChallenge.interval, (timer) {
      state = state.copyWith(sound: _sample(timer.tick));
    });
    ref.onDispose(timer.cancel);
    return initial.copyWith(
      activeHack: HackType.silence.name,
      sound: _sample(0),
    );
  }

  SoundReading _sample(int tick) {
    const prep = SilenceChallenge.preparation;
    const duration = SilenceChallenge.duration;
    final elapsed = Duration(
      milliseconds:
          (SilenceChallenge.interval.inMilliseconds * tick) %
          (prep + duration).inMilliseconds,
    );
    final armed = elapsed >= prep;
    final left = (armed ? prep + duration : prep) - elapsed;
    return SoundReading(
      -32 + 21 * sin(tick / 6),
      (left.inMilliseconds / 1000).ceil(),
      armed,
    );
  }
}

/// Show the multiplayer status strip without opening a network connection.
class _OfflineLink implements GameTransport {
  const _OfflineLink();
  @override
  Stream<GameMessage> get gameMessages => const Stream.empty();
  @override
  Stream<bool> get linkStatus => const Stream.empty();
  @override
  Future<void> sendGameMessage({
    required String type,
    required int revision,
    Map<String, dynamic> payload = const {},
  }) async {}
}
