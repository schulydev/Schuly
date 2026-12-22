/// The days the timetable pages through, as numbers: Monday to Friday, or whole weeks when anything happens on a
/// weekend, so a swipe on Friday leads to Monday and not to an empty Saturday.
class SchoolDays {
  const SchoolDays({required this.perWeek}) : assert(perWeek == 5 || perWeek == 7);

  final int perWeek;

  /// Week 0 starts on this Monday.
  static final DateTime _epoch = DateTime.utc(2018, 1, 1);
  static const int weeks = 1600;

  int get count => weeks * perWeek;

  int weekOf(DateTime d) => DateTime.utc(d.year, d.month, d.day).difference(_epoch).inDays ~/ 7;

  /// [d]'s number; a weekend counts as the Monday after it when weeks have five days.
  int indexOf(DateTime d) => d.weekday > perWeek ? (weekOf(d) + 1) * perWeek : weekOf(d) * perWeek + d.weekday - 1;

  DateTime dayAt(int index) => DateTime(_epoch.year, _epoch.month, _epoch.day + index ~/ perWeek * 7 + index % perWeek);
}
