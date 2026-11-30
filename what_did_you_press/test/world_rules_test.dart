import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:what_did_you_press/core/world_rules.dart';
import 'package:what_did_you_press/services/bomb_service.dart';

void main() {
  test('world defaults to three days and rejects invalid test overrides', () {
    expect(WorldRules.fromData(null).bombLifetime, const Duration(days: 3));
    for (final invalid in [0, -1, '60', 2592001]) {
      expect(
        WorldRules.fromData({'bombLifetimeSeconds': invalid}).bombLifetime,
        defaultBombLifetime,
      );
    }
    expect(
      WorldRules.fromData({'bombLifetimeSeconds': 60}).bombLifetime,
      const Duration(minutes: 1),
    );
  });

  test(
    'a bomb expires at its stored deadline rather than the current setting',
    () {
      final planted = DateTime.utc(2026, 11, 30);
      Map<String, dynamic> data() => {
        'lat': 38.7,
        'lng': -9.1,
        'plantedBy': 'owner',
        'status': 'armed',
        'active': true,
        'claimedBy': null,
        'createdAt': Timestamp.fromDate(planted),
      };
      final standard = Bomb.fromData('owner_0', data());
      expect(
        standard.isLive(
          planted
              .add(const Duration(days: 3))
              .subtract(const Duration(milliseconds: 1)),
        ),
        isTrue,
      );
      expect(standard.isLive(planted.add(const Duration(days: 3))), isFalse);
      final short = Bomb.fromData('owner_1', {
        ...data(),
        'lifetimeSeconds': 60,
      });
      expect(short.expiresAt.toUtc(), planted.add(const Duration(minutes: 1)));
      expect(short.isClaimable(short.expiresAt), isFalse);
      expect(defuseRewardPoints, 5);
      expect(explosionRewardPoints, 10);
    },
  );
}
