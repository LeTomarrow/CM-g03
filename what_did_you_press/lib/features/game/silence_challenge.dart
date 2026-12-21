import 'dart:async';
import 'dart:math';

/// WebRTC reports linear amplitude relative to full scale, not room pressure.
class SilenceChallenge {
  static const warningDb = -30;
  static const limitDb = -15;
  static const floorDb = -60;
  static const duration = Duration(seconds: 10);
  static const preparation = Duration(seconds: 3);
  static const interval = Duration(milliseconds: 125);

  static double? decibels(double? level) {
    if (level == null || !level.isFinite || level < 0 || level > 1) return null;
    return max(floorDb.toDouble(), 20 * log(level) / ln10);
  }

  /// The operator monitors only the incoming manual track. Sequential reads
  /// avoid a backlog of stale samples on slower devices.
  static Stream<SoundReading> monitor(Future<double?> Function() read) async* {
    final clock = Stopwatch();
    while (true) {
      final level = await read().timeout(const Duration(milliseconds: 750));
      final db = decibels(level);
      if (!clock.isRunning) clock.start();
      final elapsed = clock.elapsed;
      if (db == null || elapsed >= preparation + duration) return;
      final ready = elapsed >= preparation;
      final remaining =
          (ready ? preparation + duration : preparation) - elapsed;
      yield SoundReading(db, (remaining.inMilliseconds / 1000).ceil(), ready);
      await Future<void>.delayed(interval);
    }
  }
}

class SoundReading {
  const SoundReading(this.db, this.seconds, this.armed);
  final double db;
  final int seconds;
  final bool armed;

  bool get exceeded => armed && db > SilenceChallenge.limitDb;
}
