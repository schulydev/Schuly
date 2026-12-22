import 'dart:math' as math;

/// The horizontal grade line the subjects share. It runs to 6 and starts at 3, or lower when a grade needs it, so the
/// range grades live in gets the room and a 4 is on the same spot in every row.
class GradeScale {
  const GradeScale(this.start);

  /// The scale that fits every one of [grades].
  factory GradeScale.fitting(Iterable<num> grades) => GradeScale(grades.fold<int>(3, (low, g) => math.min(low, g.floor())).clamp(1, 3));

  final int start;

  static const int end = 6;
  static const double pass = 4;

  /// Where a grade sits, 0 at [start] and 1 at [end].
  double at(num grade) => ((grade - start) / (end - start)).clamp(0.0, 1.0);

  /// The whole grades to label.
  List<int> get ticks => [for (var g = start; g <= end; g++) g];
}

/// A dot's radius from its weight: half a grade is smaller, a double one larger, by area.
double dotRadius(double weight) => (5.5 * math.sqrt(weight.clamp(0.4, 2.5))).clamp(3.8, 8.0);

/// How far each dot moves off the line so that equal grades stay countable instead of covering each other: 0 for a
/// free spot, then up, down, further up. [xs] are the dots' positions, [gap] the distance at which two overlap.
List<int> dotLevels(List<double> xs, double gap) {
  const order = [0, -1, 1, -2, 2];
  final placed = <(double, int)>[];
  final out = List.filled(xs.length, 0);
  final byX = [for (var i = 0; i < xs.length; i++) i]..sort((a, b) => xs[a].compareTo(xs[b]));
  for (final i in byX) {
    final near = {for (final (x, level) in placed) if ((x - xs[i]).abs() < gap) level};
    final level = order.firstWhere((l) => !near.contains(l), orElse: () => 0);
    placed.add((xs[i], level));
    out[i] = level;
  }
  return out;
}
