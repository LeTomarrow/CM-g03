/// Shared world-mode defaults. Firestore settings/world may override the
/// lifetime for new bombs, so every device and the security rules agree.
const defaultBombLifetime = Duration(days: 3);
const defuseRewardPoints = 5;
const explosionRewardPoints = 10;

class WorldRules {
  const WorldRules({this.bombLifetime = defaultBombLifetime});

  final Duration bombLifetime;

  factory WorldRules.fromData(Map<String, dynamic>? data) {
    final seconds = data?['bombLifetimeSeconds'];
    return WorldRules(
      bombLifetime: seconds is int && seconds > 0 && seconds <= 2592000
          ? Duration(seconds: seconds)
          : defaultBombLifetime,
    );
  }
}

String formatBombLifetime(Duration duration) {
  if (duration.inSeconds % Duration.secondsPerDay == 0) {
    return '${duration.inDays} dias';
  }
  if (duration.inDays > 0) {
    return '${duration.inDays} d ${duration.inHours % 24} h';
  }
  if (duration.inSeconds % Duration.secondsPerHour == 0) {
    return '${duration.inHours} h';
  }
  if (duration.inHours > 0) {
    return '${duration.inHours} h ${duration.inMinutes % 60} min';
  }
  if (duration.inSeconds % Duration.secondsPerMinute == 0) {
    return '${duration.inMinutes} min';
  }
  if (duration.inMinutes > 0) {
    return '${duration.inMinutes} min ${duration.inSeconds % 60} s';
  }
  return '${duration.inSeconds} s';
}
