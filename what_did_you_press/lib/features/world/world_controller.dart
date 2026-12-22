import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:what_did_you_press/core/geo.dart';
import 'package:what_did_you_press/core/world_rules.dart';
import 'package:what_did_you_press/services/bomb_service.dart';
import 'package:what_did_you_press/services/location_service.dart';
import 'package:what_did_you_press/services/service_providers.dart';

/// Resubscribe to nearby bombs after moving this far from the last query.
const double _requeryDistanceMeters = 500;

const _unset = Object();

class WorldState {
  const WorldState({
    this.position,
    this.nearby = const [],
    this.uid,
    this.busy = false,
    this.points = 0,
    this.rules = const WorldRules(),
    this.error,
  });

  final Position? position;

  /// Live bombs nearby, closest first.
  final List<Bomb> nearby;

  /// This player's id, to tell their own bombs apart.
  final String? uid;
  final bool busy;
  final int points;
  final WorldRules rules;
  final String? error;

  WorldState copyWith({
    Position? position,
    List<Bomb>? nearby,
    String? uid,
    bool? busy,
    int? points,
    WorldRules? rules,
    Object? error = _unset,
  }) => WorldState(
    position: position ?? this.position,
    nearby: nearby ?? this.nearby,
    uid: uid ?? this.uid,
    busy: busy ?? this.busy,
    points: points ?? this.points,
    rules: rules ?? this.rules,
    error: error == _unset ? this.error : error as String?,
  );
}

final worldControllerProvider =
    NotifierProvider.autoDispose<WorldController, WorldState>(
      WorldController.new,
    );

/// MVVM ViewModel of [WorldPage]: follows the GPS, keeps the nearby bomb query
/// in step with the player, and runs plant/claim actions.
class WorldController extends Notifier<WorldState> {
  late BombService _bombs;
  LocationWatch? _positionWatch;
  StreamSubscription<List<Bomb>>? _bombSubscription;
  Position? _queriedAt;
  StreamSubscription<int>? _pointsSubscription;
  StreamSubscription<WorldRules>? _rulesSubscription;
  StreamSubscription<List<Bomb>>? _ownSubscription;
  Timer? _expiryTimer;
  List<Bomb> _ownBombs = [];
  List<Bomb> _observedNearby = [];
  bool _settling = false;

  @override
  WorldState build() {
    _bombs = ref.read(bombServiceProvider);
    ref.onDispose(() {
      _positionWatch?.cancel();
      _bombSubscription?.cancel();
      _pointsSubscription?.cancel();
      _rulesSubscription?.cancel();
      _ownSubscription?.cancel();
      _expiryTimer?.cancel();
    });
    Future.microtask(() {
      if (!ref.mounted) return;
      _pointsSubscription = _bombs.watchPoints().listen((points) {
        if (ref.mounted) {
          state = state.copyWith(points: points, uid: _bombs.uid);
        }
      }, onError: _reportError);
      _rulesSubscription = _bombs.watchRules().listen((rules) {
        if (ref.mounted) state = state.copyWith(rules: rules);
      }, onError: _reportError);
      _ownSubscription = _bombs.watchOwnBombs().listen((bombs) {
        _ownBombs = bombs;
        unawaited(_refreshBombs());
      }, onError: _reportError);
      _expiryTimer = Timer.periodic(const Duration(seconds: 5), (_) {
        unawaited(_refreshBombs());
      });
      unawaited(_startLocation().catchError(_reportError));
    });
    return const WorldState();
  }

  Future<void> _startLocation() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      if (ref.mounted) {
        state = state.copyWith(error: 'Ativa a localização do telemóvel.');
      }
      return;
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (!ref.mounted) return;
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      state = state.copyWith(error: 'Sem acesso à localização, não há mundo.');
      return;
    }
    final location = ref.read(locationServiceProvider);
    _positionWatch = location.watch(
      _onPosition,
      precise: true,
      onError: (Object error) {
        if (ref.mounted) {
          state = state.copyWith(error: 'Perdemos o sinal de GPS.');
        }
      },
    );
    // The stream only speaks when the player moves, so ask for a fix now
    // instead of waiting on the first movement.
    if (location.last == null) {
      try {
        final position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
          ),
        );
        if (ref.mounted) location.report(position);
      } catch (_) {
        // The stream will report the position, or its own error.
      }
    }
  }

  void _onPosition(Position position) {
    if (!ref.mounted) return;
    state = state.copyWith(position: position);
    final queried = _queriedAt;
    if (queried != null &&
        distanceMeters(
              queried.latitude,
              queried.longitude,
              position.latitude,
              position.longitude,
            ) <
            _requeryDistanceMeters) {
      return;
    }
    _queriedAt = position;
    _bombSubscription?.cancel();
    _bombSubscription = _bombs
        .watchNearbyBombs(position.latitude, position.longitude)
        .listen(
          (bombs) {
            if (ref.mounted) {
              _observedNearby = bombs;
              unawaited(_refreshBombs());
            }
          },
          onError: (Object error) {
            if (ref.mounted) {
              state = state.copyWith(error: _errorMessage(error));
            }
          },
        );
  }

  void _reportError(Object error) {
    if (ref.mounted) state = state.copyWith(error: _errorMessage(error));
  }

  /// Expiry is checked while radar is open, even without new GPS/snapshots.
  /// Own bombs are included so moving away does not prevent their rewards.
  Future<void> _refreshBombs() async {
    if (!ref.mounted) return;
    final now = DateTime.now();
    state = state.copyWith(
      nearby: _observedNearby.where((bomb) => bomb.isLive(now)).toList(),
      uid: _bombs.uid,
    );
    if (_settling) return;
    _settling = true;
    try {
      final expired = {
        for (final bomb in [..._ownBombs, ..._observedNearby])
          if (bomb.active && !bomb.expiresAt.isAfter(now)) bomb.id,
      };
      for (final id in expired) {
        if (!ref.mounted) return;
        await _bombs.settleExpiredBomb(id);
      }
    } catch (error) {
      _reportError(error);
    } finally {
      _settling = false;
    }
  }

  /// Plants a bomb where the player stands; true on success.
  Future<bool> plant() => _run((position) async {
    await _bombs.plantBomb(position.latitude, position.longitude);
  });

  /// Locks [bomb] for this player; true if the lobby can now be opened.
  /// The lobby abandons the claim if the player leaves before starting.
  Future<bool> claim(Bomb bomb) => _run((position) async {
    await _bombs.claimBomb(bomb.id, position.latitude, position.longitude);
  });

  Future<bool> _run(Future<void> Function(Position position) action) async {
    final position = state.position;
    if (state.busy || position == null) return false;
    state = state.copyWith(busy: true, error: null);
    try {
      await action(position);
      return true;
    } catch (error) {
      if (ref.mounted) state = state.copyWith(error: _errorMessage(error));
      return false;
    } finally {
      if (ref.mounted) state = state.copyWith(busy: false);
    }
  }

  String _errorMessage(Object error) {
    if (error is BombException) {
      return switch (error.reason) {
        BombFailure.tooFar => 'Aproxima-te mais da bomba.',
        BombFailure.busy => 'Outra equipa já está nesta bomba.',
        BombFailure.gone => 'Esta bomba já não existe.',
        BombFailure.ownBomb => 'Não podes desarmar a tua própria bomba.',
        BombFailure.limitReached =>
          'Já tens $maxActiveBombs bombas ativas no mapa.',
      };
    }
    if (error is FirebaseException) {
      return switch (error.code) {
        // Usually a client clock far off the server's, or a race we lost.
        'permission-denied' => 'Ação recusada pelo servidor. Tenta novamente.',
        'operation-not-allowed' => 'O início de sessão anónimo não está ativo.',
        'unavailable' || 'network-request-failed' =>
          'Não foi possível ligar. Verifica a ligação à Internet.',
        _ => 'Algo correu mal. Tenta novamente. (${error.code})',
      };
    }
    return 'Algo correu mal. Tenta novamente.';
  }
}
