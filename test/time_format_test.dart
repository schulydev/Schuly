import 'package:flutter_test/flutter_test.dart';
import 'package:schuly/utils/time_format.dart';

void main() {
  test('clock times are two digits each', () {
    expect(formatClock(8, 5), '08:05');
    expect(formatClock(23, 59), '23:59');
    expect(formatHm(DateTime(2026, 11, 3, 7, 0)), '07:00');
  });
}
