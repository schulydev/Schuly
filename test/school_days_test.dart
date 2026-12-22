import 'package:flutter_test/flutter_test.dart';
import 'package:schuly/domain/school_days.dart';

void main() {
  test('a five-day week leads from Friday to Monday', () {
    const days = SchoolDays(perWeek: 5);
    final friday = days.indexOf(DateTime(2026, 11, 6));
    expect(days.dayAt(friday), DateTime(2026, 11, 6));
    expect(days.dayAt(friday + 1), DateTime(2026, 11, 9));
    expect(days.indexOf(DateTime(2026, 11, 7)), friday + 1);
  });

  test('a seven-day week keeps the weekend', () {
    const days = SchoolDays(perWeek: 7);
    final friday = days.indexOf(DateTime(2026, 11, 6));
    expect(days.dayAt(friday + 1), DateTime(2026, 11, 7));
  });

  test('days map there and back over the clock change', () {
    for (final perWeek in [5, 7]) {
      final days = SchoolDays(perWeek: perWeek);
      for (var d = DateTime(2026, 3, 23); d.isBefore(DateTime(2026, 11, 9)); d = DateTime(d.year, d.month, d.day + 1)) {
        if (d.weekday <= perWeek) expect(days.dayAt(days.indexOf(d)), d);
      }
    }
  });
}
