import 'package:flutter_test/flutter_test.dart';
import 'package:schuly/domain/grade_scale.dart';

void main() {
  test('the scale starts at 3, or lower when a grade needs it', () {
    expect(GradeScale.fitting([4.5, 6]).start, 3);
    expect(GradeScale.fitting([]).start, 3);
    expect(GradeScale.fitting([2.75, 5]).start, 2);
    expect(GradeScale.fitting([1]).start, 1);
    expect(const GradeScale(3).at(4), closeTo(1 / 3, 1e-9));
    expect(const GradeScale(3).at(6), 1);
    expect(const GradeScale(3).at(1), 0);
  });

  test('grades that would cover each other move off the line, the others stay', () {
    expect(dotLevels([10, 50, 90], 9), [0, 0, 0]);
    expect(dotLevels([50, 50, 50], 9), [0, -1, 1]);
    expect(dotLevels([90, 50, 55], 9), [0, 0, -1]);
  });

  test('a heavier grade has a larger dot, within bounds', () {
    expect(dotRadius(0.5), lessThan(dotRadius(1)));
    expect(dotRadius(2), greaterThan(dotRadius(1)));
    expect(dotRadius(50), 8);
  });
}
