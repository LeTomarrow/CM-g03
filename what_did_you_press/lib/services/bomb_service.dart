import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:what_did_you_press/core/geo.dart';
import 'package:what_did_you_press/core/world_rules.dart';
import 'package:what_did_you_press/services/anonymous_sign_in.dart';

/// The rules cannot see GPS, so this distance is only checked on the client.
const double claimRadiusMeters = 50;

/// Durations and slot count mirror firestore.rules.
const Duration bombLifetime = defaultBombLifetime;
const Duration claimLease = Duration(minutes: 10);
const int maxActiveBombs = 3;

/// Geohash precision used for nearby queries (~4.9 km cells); with the
/// neighbouring cells this covers at least [nearbyRadiusMeters] in Portugal.
const int _queryPrecision = 5;
const double nearbyRadiusMeters = 3000;

enum BombOutcome { defused, exploded, abandoned }

enum BombFailure { gone, busy, tooFar, ownBomb, limitReached }

class BombException implements Exception {
  const BombException(this.reason);

  final BombFailure reason;

  @override
  String toString() => 'BombException(${reason.name})';
}

/// An open-world bomb as stored in Firestore `bombs/{id}`.
class Bomb {
  const Bomb({
    required this.id,
    required this.lat,
    required this.lng,
    required this.plantedBy,
    required this.status,
    required this.active,
    required this.claimedBy,
    required this.claimExpiresAt,
    required this.expiresAt,
  });

  final String id;
  final double lat;
  final double lng;
  final String plantedBy;
  final String status;
  final bool active;
  final String? claimedBy;
  final DateTime? claimExpiresAt;
  final DateTime expiresAt;

  bool isLive(DateTime now) => active && expiresAt.isAfter(now);

  /// Short, stable name shown to players. IDs are `{uid}_{slot}`, so a plain
  /// prefix would repeat across one player's bombs; hash the whole ID instead.
  String get code {
    const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    // Stays below 2^53, so web (JS numbers) and native agree.
    var hash = 7;
    for (final unit in id.codeUnits) {
      hash = (hash * 31 + unit) & 0x3fffffff;
    }
    // Spread the last characters (the slot) over every output letter.
    for (var round = 0; round < 3; round++) {
      hash = ((hash >> 13) ^ (hash * 0x5bd1)) & 0x3fffffff;
    }
    return List.generate(4, (i) => alphabet[(hash >> (i * 5)) & 31]).join();
  }

  bool isLeased(DateTime now) {
    return status == 'claimed' && claimExpiresAt!.isAfter(now);
  }

  /// Armed, or claimed by a pair whose lease ran out.
  bool isClaimable(DateTime now) {
    return isLive(now) && (status == 'armed' || !isLeased(now));
  }

  double distanceTo(double lat, double lng) {
    return distanceMeters(lat, lng, this.lat, this.lng);
  }

  factory Bomb.fromSnapshot(DocumentSnapshot<Map<String, dynamic>> snapshot) {
    return Bomb.fromData(snapshot.id, snapshot.data()!);
  }

  factory Bomb.fromData(String id, Map<String, dynamic> data) {
    // Timestamps are null while our own serverTimestamp() write is pending.
    final createdAt =
        (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now();
    final claimedAt = data['status'] == 'claimed'
        ? (data['claimedAt'] as Timestamp?)?.toDate() ?? DateTime.now()
        : null;
    return Bomb(
      id: id,
      lat: (data['lat'] as num).toDouble(),
      lng: (data['lng'] as num).toDouble(),
      plantedBy: data['plantedBy'] as String,
      status: data['status'] as String,
      active: data['active'] as bool,
      claimedBy: data['claimedBy'] as String?,
      claimExpiresAt: claimedAt?.add(claimLease),
      expiresAt: createdAt.add(
        Duration(
          seconds: data['lifetimeSeconds'] as int? ?? bombLifetime.inSeconds,
        ),
      ),
    );
  }
}

/// Use after Firebase.initializeApp(). Rule violations surface as
/// FirebaseException(permission-denied); expected failures as BombException.
class BombService {
  BombService({FirebaseAuth? auth, FirebaseFirestore? firestore})
    : _auth = auth ?? FirebaseAuth.instance,
      _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  String? get uid => _auth.currentUser?.uid;

  CollectionReference<Map<String, dynamic>> get _bombs =>
      _firestore.collection('bombs');

  Future<String> _signedInUid() async {
    await ensureSignedIn(_auth);
    return _auth.currentUser!.uid;
  }

  /// Plants in the player's first free slot ({uid}_0..2).
  Future<String> plantBomb(double lat, double lng) async {
    final uid = await _signedInUid();
    final rules = WorldRules.fromData(
      (await _firestore.doc('settings/world').get()).data(),
    );
    final roundId = List.generate(
      16,
      (_) => Random.secure().nextInt(256),
    ).map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
    // Settle expired slots before replacing them, preserving their reward.
    for (var slot = 0; slot < maxActiveBombs; slot++) {
      await settleExpiredBomb('${uid}_$slot');
    }
    return _firestore.runTransaction((transaction) async {
      for (var slot = 0; slot < maxActiveBombs; slot++) {
        final ref = _bombs.doc('${uid}_$slot');
        final snapshot = await transaction.get(ref);
        if (snapshot.exists && snapshot.data()!['active'] == true) {
          continue;
        }
        transaction.set(ref, {
          'lat': lat,
          'lng': lng,
          'geohash': encodeGeohash(lat, lng),
          'plantedBy': uid,
          'status': 'armed',
          'active': true,
          'claimedBy': null,
          'claimedAt': null,
          'createdAt': FieldValue.serverTimestamp(),
          'lifetimeSeconds': rules.bombLifetime.inSeconds,
          'roundId': roundId,
        });
        return ref.id;
      }
      throw const BombException(BombFailure.limitReached);
    });
  }

  /// Locks the bomb for one game ([claimLease]); the claimer then hosts an
  /// ordinary room as operator. Claiming again with the same identity is safe.
  Future<void> claimBomb(String bombId, double lat, double lng) async {
    final uid = await _signedInUid();
    final ref = _bombs.doc(bombId);
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(ref);
      if (!snapshot.exists) throw const BombException(BombFailure.gone);
      final bomb = Bomb.fromSnapshot(snapshot);
      final now = DateTime.now();
      if (!bomb.isLive(now)) throw const BombException(BombFailure.gone);
      if (bomb.plantedBy == uid) {
        throw const BombException(BombFailure.ownBomb);
      }
      if (bomb.isLeased(now)) {
        if (bomb.claimedBy == uid) return;
        throw const BombException(BombFailure.busy);
      }
      if (bomb.distanceTo(lat, lng) > claimRadiusMeters) {
        throw const BombException(BombFailure.tooFar);
      }
      transaction.update(ref, {
        'status': 'claimed',
        'claimedBy': uid,
        'claimedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  /// Resolves a claimed game and writes its immutable reward in one transaction.
  /// Expiration takes precedence over a late game result.
  Future<void> resolveBomb(String bombId, BombOutcome outcome) =>
      _resolve(bombId, outcome: outcome);

  /// Any signed-in player may settle an expired bomb, including its planter.
  Future<void> settleExpiredBomb(String bombId) => _resolve(bombId);

  Future<void> _resolve(String bombId, {BombOutcome? outcome}) async {
    final caller = await _signedInUid();
    final ref = _bombs.doc(bombId);
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(ref);
      if (!snapshot.exists || snapshot.data()!['active'] != true) return;
      final bomb = Bomb.fromSnapshot(snapshot);
      final expired = !bomb.expiresAt.isAfter(DateTime.now());
      if (outcome == null && !expired) return;
      if (!expired && (bomb.status != 'claimed' || bomb.claimedBy != caller)) {
        throw const BombException(BombFailure.busy);
      }
      if (!expired && outcome == BombOutcome.abandoned) {
        transaction.update(ref, {
          'status': 'armed',
          'claimedBy': null,
          'claimedAt': null,
        });
        return;
      }
      final result = expired ? BombOutcome.exploded : outcome!;
      final roundId = snapshot.data()!['roundId'] as String? ?? bombId;
      final recipient = result == BombOutcome.defused ? caller : bomb.plantedBy;
      transaction.update(ref, {
        'status': result.name,
        'active': false,
        'resolvedBy': caller,
        'resolvedAt': FieldValue.serverTimestamp(),
      });
      transaction.set(_firestore.collection('worldRewards').doc(roundId), {
        'bombId': bombId,
        'recipient': recipient,
        'points': result == BombOutcome.defused
            ? defuseRewardPoints
            : explosionRewardPoints,
        'outcome': result.name,
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
  }

  /// Scores are the sum of immutable receipts; clients cannot edit a balance.
  Stream<int> watchPoints() async* {
    final player = await _signedInUid();
    yield* _firestore
        .collection('worldRewards')
        .where('recipient', isEqualTo: player)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs.fold<int>(
            0,
            (total, doc) => total + (doc.data()['points'] as int),
          ),
        );
  }

  Stream<WorldRules> watchRules() async* {
    await _signedInUid();
    yield* _firestore
        .doc('settings/world')
        .snapshots()
        .map((snapshot) => WorldRules.fromData(snapshot.data()));
  }

  /// Own bombs are observed even when the player has moved away from them.
  Stream<List<Bomb>> watchOwnBombs() async* {
    final player = await _signedInUid();
    yield* _bombs
        .where('plantedBy', isEqualTo: player)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map(Bomb.fromSnapshot)
              .where((bomb) => bomb.active)
              .toList(),
        );
  }

  /// Active bombs (including pending expiration) within [nearbyRadiusMeters], closest first. Resubscribe when
  /// the player moves far, since the queried cells are fixed per stream.
  Stream<List<Bomb>> watchNearbyBombs(double lat, double lng) {
    final latest = <String, List<Bomb>>{};
    final subscriptions = <StreamSubscription<Object?>>[];
    var cancelled = false;
    late final StreamController<List<Bomb>> controller;

    void emit() {
      final bombs =
          latest.values
              .expand((cell) => cell)
              .where((bomb) => bomb.distanceTo(lat, lng) <= nearbyRadiusMeters)
              .toList()
            ..sort(
              (a, b) =>
                  a.distanceTo(lat, lng).compareTo(b.distanceTo(lat, lng)),
            );
      controller.add(bombs);
    }

    Future<void> subscribe() async {
      await ensureSignedIn(_auth);
      if (cancelled) return;
      for (final cell in coveringCells(lat, lng, _queryPrecision)) {
        final query = _bombs
            .where('active', isEqualTo: true)
            .where('geohash', isGreaterThanOrEqualTo: cell)
            .where('geohash', isLessThan: '$cell~');
        subscriptions.add(
          query.snapshots().listen((snapshot) {
            latest[cell] = snapshot.docs.map(Bomb.fromSnapshot).toList();
            emit();
          }, onError: controller.addError),
        );
      }
    }

    controller = StreamController<List<Bomb>>(
      onListen: () => subscribe().catchError(controller.addError),
      onCancel: () async {
        cancelled = true;
        for (final subscription in subscriptions) {
          await subscription.cancel();
        }
      },
    );
    return controller.stream;
  }
}
