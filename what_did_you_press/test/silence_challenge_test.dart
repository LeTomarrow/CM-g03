import 'package:flutter_test/flutter_test.dart';
import 'package:what_did_you_press/features/game/silence_challenge.dart';

void main() {
  test(
    'WebRTC amplitude uses a finite display floor and ignores invalid stats',
    () {
      expect(SilenceChallenge.decibels(0), -60);
      expect(SilenceChallenge.decibels(.1), closeTo(-20, .001));
      expect(SilenceChallenge.decibels(1), 0);
      expect(SilenceChallenge.decibels(double.nan), isNull);
      expect(SilenceChallenge.decibels(2), isNull);
    },
  );
  test('warning and exact threshold do not detonate the bomb', () {
    expect(const SoundReading(-30, 7, true).exceeded, isFalse);
    expect(const SoundReading(-15, 3, true).exceeded, isFalse);
    expect(const SoundReading(-14.9, 3, true).exceeded, isTrue);
    expect(const SoundReading(-10, 1, false).exceeded, isFalse);
  });
  test('quiet audio finishes the full ten-second challenge safely', () async {
    final readings = await SilenceChallenge.monitor(() async => .01).toList();
    expect(readings.first.armed, isFalse);
    expect(readings.firstWhere((sample) => sample.armed).seconds, 10);
    expect(readings.last.seconds, 1);
    expect(readings.any((sample) => sample.exceeded), isFalse);
  });
}
