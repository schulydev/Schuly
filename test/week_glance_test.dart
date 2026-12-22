import 'package:flutter_test/flutter_test.dart';
import 'package:schuly/ui/timetable/week_glance.dart';
import 'package:schuly_api/schuly_api.dart';

AgendaEntryDto _entry(AgendaEntryType type, DateTime from, DateTime to) => AgendaEntryDto((b) => b
  ..title = 'x'
  ..entryType = type
  ..date = from
  ..endDate = to);

void main() {
  final agenda = [
    _entry(AgendaEntryType.lesson, DateTime(2026, 11, 3, 8, 20), DateTime(2026, 11, 3, 9, 55)),
    _entry(AgendaEntryType.lesson, DateTime(2026, 11, 5, 13, 10), DateTime(2026, 11, 5, 16, 40)),
    _entry(AgendaEntryType.event, DateTime(2026, 11, 6, 19), DateTime(2026, 11, 6, 22)),
    _entry(AgendaEntryType.holiday, DateTime(2026, 12, 21), DateTime(2027, 1, 1)),
  ];

  test('the hours come from all lessons and stay the same in an ordinary week', () {
    expect(weekHours(agenda, const []), (8, 17));
    expect(weekHours(const [], const []), (8, 17));
  });

  test('something outside of them widens only its own week', () {
    expect(weekHours(agenda, [(DateTime(2026, 11, 6, 19), DateTime(2026, 11, 6, 22))]), (8, 22));
  });
}
