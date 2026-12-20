import 'package:flutter_test/flutter_test.dart';
import 'package:what_did_you_press/core/nearby_alert_rules.dart';

void main() {
  final t0 = DateTime(2026);
  bool step(NearbyEdgeDetector d, int enter, int exit, [int min = 0]) =>
      d.update(enterCount: enter, exitCount: exit,
          now: t0.add(Duration(minutes: min)));

  test('notifies only on 0 -> >0', () {
    final d = NearbyEdgeDetector();
    expect(step(d, 0, 0), isFalse);
    expect(step(d, 1, 1), isTrue);
    expect(step(d, 2, 2), isFalse); // still near, more bombs: no spam
  });

  test('border jitter does not re-trigger', () {
    final d = NearbyEdgeDetector();
    expect(step(d, 1, 1), isTrue);
    expect(step(d, 0, 1), isFalse); // left inner ring only: still near
    expect(step(d, 1, 1), isFalse);
  });

  test('cooldown blocks quick re-entry, then allows it', () {
    final d = NearbyEdgeDetector();
    expect(step(d, 1, 1, 0), isTrue);
    expect(step(d, 0, 0, 1), isFalse);
    expect(step(d, 1, 1, 2), isFalse); // within 10 min
    expect(step(d, 0, 0, 3), isFalse);
    expect(step(d, 1, 1, 15), isTrue);
  });
}