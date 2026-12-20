// Decides when "bombs nearby" becomes true, so the alert fires once per
// arrival instead of on every snapshot. Pure, so it is unit-testable.

class NearbyEdgeDetector {
  NearbyEdgeDetector({
    this.cooldown = const Duration(minutes: 10),
    bool near = false,
    DateTime? lastNotified,
  }) : _near = near,
       _lastNotified = lastNotified;

  final Duration cooldown;
  bool _near;
  DateTime? _lastNotified;

  bool get near => _near;
  DateTime? get lastNotified => _lastNotified;

  // [enterCount]: bombs within the inner radius; [exitCount]: within the
  // outer one. Returns true when a notification should be shown.

  bool update({
    required int enterCount,
    required int exitCount,
    required DateTime now,
  }) {
    if (_near) {
      // Only "leave" once nothing is left even in the wider ring
      if (exitCount == 0) _near = false;
      return false; 
    }

    if (enterCount == 0) return false;
    
    _near = true;
    
    final last = _lastNotified;
    if (last != null && now.difference(last) < cooldown) return false;
    
    _lastNotified = now;
    return true;
  }
}