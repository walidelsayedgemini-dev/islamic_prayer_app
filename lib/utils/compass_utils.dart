/// Returns a normalized compass heading in [0, 360), or null for an
/// unavailable/non-finite sensor value.
double? normalizeHeading(double? heading) {
  if (heading == null || !heading.isFinite) return null;
  final normalized = heading % 360;
  return normalized < 0 ? normalized + 360 : normalized;
}

/// Smooth a compass heading along the shortest circular path.
///
/// Invalid new samples are ignored. If the current value is invalid, the first
/// valid sample is returned immediately rather than blending from an artificial
/// north/zero starting point.
double smoothHeading(
  double currentHeading,
  double newHeading, [
  double alpha = 0.15,
]) {
  final next = normalizeHeading(newHeading);
  if (next == null) return normalizeHeading(currentHeading) ?? 0;
  final current = normalizeHeading(currentHeading);
  if (current == null) return next;
  final safeAlpha = alpha.isFinite ? alpha.clamp(0.0, 1.0).toDouble() : 0.15;
  var difference = (next - current) % 360;
  if (difference > 180) difference -= 360;
  if (difference < -180) difference += 360;
  return normalizeHeading(current + safeAlpha * difference)!;
}
