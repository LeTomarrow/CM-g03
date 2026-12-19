import 'package:what_did_you_press/core/manual_data.dart';
import 'package:what_did_you_press/features/game/silence_challenge.dart';
import 'package:what_did_you_press/features/game/bomb_engine.dart';
import 'package:what_did_you_press/features/game/bomb_loadout.dart';

/// Immutable state rendered by both bomb views.
class GameState {
  const GameState({
    required this.timeLeft,
    required this.strikes,
    required this.status,
    required this.loadout,
    this.connectionNotice,
    this.playerName = 'Operador',
    this.partnerName = 'Parceiro',
    this.activeHack,
    this.sound,
    this.started = false,
    this.partnerSilent = false,
    this.partnerAway = false,
    this.reconnecting = false,
    this.microphoneMuted = false,
  });

  factory GameState.initial() => GameState(
    timeLeft: Duration(minutes: 5),
    strikes: 0,
    status: BombEngineStatus.running,
    loadout: BombLoadout.generate(seed: 0),
  );

  final Duration timeLeft;
  final int strikes;
  final BombEngineStatus status;
  final BombLoadout loadout;
  final String? connectionNotice;
  final String playerName;
  final String partnerName;
  final String? activeHack;
  final SoundReading? sound;
  bool get jammed => hack == HackType.communications;
  bool get voiceMuted => microphoneMuted || jammed;
  final bool started;
  final bool microphoneMuted;

  /// No message from the partner for a few seconds.
  final bool partnerSilent;

  /// The partner reported that their app went to the background.
  final bool partnerAway;

  /// The transport is re-establishing a dropped connection.
  final bool reconnecting;

  /// The attack whose effects are showing, only while the bomb is live.
  HackType? get hack {
    if (connectionNotice != null || status != BombEngineStatus.running) {
      return null;
    }
    return HackType.values.asNameMap()[activeHack];
  }

  // Only the operator sees the sensor and must warn their partner.
  HackType? get manualHack => hack == HackType.silence ? null : hack;

  /// Visible warning while the session is still running, if any.
  String? get linkWarning {
    if (connectionNotice != null) return null;
    if (reconnecting) {
      return 'Ligação perdida. A tentar voltar a ligar…';
    }
    if (partnerAway) {
      return 'O parceiro saiu da app. A bomba continua a contar.';
    }
    if (partnerSilent) {
      return 'Sem resposta do parceiro. A tentar manter a ligação…';
    }
    return null;
  }

  GameState copyWith({
    Duration? timeLeft,
    int? strikes,
    BombEngineStatus? status,
    bool? started,
    BombLoadout? loadout,
    String? connectionNotice,
    String? playerName,
    String? partnerName,
    String? activeHack,
    SoundReading? sound,
    bool clearHack = false,
    bool? partnerSilent,
    bool? partnerAway,
    bool? reconnecting,
    bool? microphoneMuted,
  }) => GameState(
    timeLeft: timeLeft ?? this.timeLeft,
    strikes: strikes ?? this.strikes,
    status: status ?? this.status,
    started: started ?? this.started,
    loadout: loadout ?? this.loadout,
    connectionNotice: connectionNotice ?? this.connectionNotice,
    playerName: playerName ?? this.playerName,
    partnerName: partnerName ?? this.partnerName,
    sound:
        clearHack || (activeHack != null && activeHack != HackType.silence.name)
        ? null
        : sound ?? this.sound,
    activeHack: clearHack ? null : activeHack ?? this.activeHack,
    partnerSilent: partnerSilent ?? this.partnerSilent,
    partnerAway: partnerAway ?? this.partnerAway,
    reconnecting: reconnecting ?? this.reconnecting,
    microphoneMuted: microphoneMuted ?? this.microphoneMuted,
  );
}
