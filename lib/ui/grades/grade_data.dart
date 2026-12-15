import 'package:schuly_api/schuly_api.dart';

import '../../domain/absence_rows.dart' show isBbbWebsite;
import '../../domain/grade_report.dart';
import '../../l10n/app_localizations.dart';
import '../../services/active_account_service.dart';
import '../../services/school_data_service.dart';

/// Class (subject) names by class id: from the profile, then from the class list.
Map<String?, String?> subjectNames(SchoolDataService svc) => <String?, String?>{
      for (final c in (svc.me?.classes ?? const <UserClassDto>[])) c.classId: c.className,
      ...svc.classNameById,
    };

DateTime? examDay(ExamDto e) => e.date == null ? null : DateTime(e.date!.year, e.date!.month, e.date!.day);

/// A semester as `year * 10 + half` (half 1 from August, half 2 from February), a whole school year as `year * 10`,
/// and 0 for undated entries.
int semesterKey(DateTime? d) {
  if (d == null) return 0;
  if (d.month >= 8) return d.year * 10 + 1;
  if (d.month <= 1) return (d.year - 1) * 10 + 1;
  return (d.year - 1) * 10 + 2;
}

bool isYearKey(int key) => key != 0 && key % 10 == 0;

bool inPeriod(int period, int key) => isYearKey(period) ? key ~/ 10 == period ~/ 10 : key == period;

/// The pickable periods, newest first: each school year with both halves also gets a whole-year option.
List<int> periodsFor(Iterable<int> keys) {
  final semKeys = keys.toSet();
  final years = {for (final k in semKeys) k ~/ 10}.toList()..sort((a, b) => b.compareTo(a));
  final out = <int>[];
  for (final y in years) {
    if (y == 0) {
      out.add(0);
      continue;
    }
    final halves = [for (final h in [2, 1]) if (semKeys.contains(y * 10 + h)) y * 10 + h];
    if (halves.length > 1) out.add(y * 10);
    out.addAll(halves);
  }
  return out;
}

/// The newest semester among [keys], or the first period when there is none.
int defaultPeriod(List<int> periods) {
  final semesters = periods.where((k) => k != 0 && !isYearKey(k));
  if (semesters.isEmpty) return periods.isEmpty ? 0 : periods.first;
  return semesters.reduce((a, b) => a > b ? a : b);
}

/// The student's graded exams grouped by class the way the web does it, with BBB's rules only for BBB schools.
List<GradeGroup> gradeGroups(SchoolDataService svc, {String unnamed = ''}) {
  final mine = svc.myGradesByExam;
  final names = subjectNames(svc);
  final rows = [
    for (final e in svc.exams)
      if (e.id != null && mine[e.id] != null)
        ExamGrade(exam: e, subject: names[e.classId] ?? unnamed, date: examDay(e), score: mine[e.id]!.score ?? 0, weighting: mine[e.id]!.weighting ?? 1, schoolId: e.schoolId, classNames: mine[e.id]!.classNames?.toList() ?? const []),
  ];
  final schools = ActiveAccountService.instance.schools;
  final bbb = {for (final s in schools) if (isBbbWebsite(s.website)) s.id};
  // A report doesn't say which school it's from, so it only follows BBB's rules when that is the only school.
  final onlyBbb = schools.isNotEmpty && bbb.length == schools.length;
  return buildGradeGroups(rows, svc.reports, (id) => id != null ? bbb.contains(id) : onlyBbb);
}

/// "Semester 1 · 26/27", "School year 25/26" or "Undated".
String periodLabel(AppLocalizations t, int key) {
  if (key == 0) return t.periodUndated;
  final year = key ~/ 10, half = key % 10;
  final a = (year % 100).toString().padLeft(2, '0');
  final b = ((year + 1) % 100).toString().padLeft(2, '0');
  return half == 0 ? t.periodYear('$a/$b') : t.periodSemester(half, '$a/$b');
}
