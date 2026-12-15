import 'package:built_collection/built_collection.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schuly/domain/grade_report.dart';
import 'package:schuly_api/schuly_api.dart';

// The same cases as the web's grade-report.spec.ts, so both show the same numbers.
var _id = 0;
ExamGrade _exam(String subject, String? date, double score, {double weighting = 1, String name = 'Test', List<String> classNames = const []}) => ExamGrade(
      exam: ExamDto((b) => b
        ..id = 'e${++_id}'
        ..name = name
        ..classAverage = 4.5),
      subject: subject,
      date: date == null ? null : DateTime.parse(date),
      score: score,
      weighting: weighting,
      schoolId: 's1',
      classNames: classNames,
    );

SemesterReportDto _report(String className, int year, int half, Map<String, Object> subjects, [double? average]) => SemesterReportDto((b) => b
  ..schoolUserId = 'u1'
  ..programCode = className.substring(0, 2)
  ..schoolYearStart = year
  ..semesterHalf = half
  ..className = className
  ..gradeAverage = average
  ..subjects = ListBuilder([
    for (final e in subjects.entries)
      SemesterSubjectGradeDto((s) => s
        ..subjectCode = e.key
        ..subjectName = e.key
        ..grade = e.value is num ? (e.value as num).toDouble() : null
        ..marker = e.value is String ? e.value as String : null),
  ]));

bool _bbb(String? _) => true;
bool _other(String? _) => false;

void main() {
  test('uses the real report over anything calculated', () {
    final semester = buildGradeGroups([_exam('Deutsch', '2025-09-03', 5.2)], [_report('BM23d', 2025, 1, {'Deutsch': 5}, 4.4)], _bbb).single.semesters.single;
    expect(semester.expected, isFalse);
    expect(semester.average, 4.4);
    expect(semester.subjects.single.grade, 5);
    expect(semester.subjects.single.exact, 5.2);
  });

  test('calculates the expected semester at BBB, without IDAF', () {
    final grades = [_exam('Deutsch', '2026-09-03', 5.1), _exam('Deutsch', '2026-10-22', 4), _exam('Mathematik Schwerpunkt', '2026-10-22', 3), _exam('Interdisziplinäres Arbeiten in den Fächern', '2026-09-25', 5)];
    final group = buildGradeGroups(grades, [_report('BM23d', 2025, 1, {'Deutsch': 5, 'Mathematik Schwerpunkt': 3, 'IDAF': 5.5}, 4.4)], _bbb).single;
    final current = group.semesters.last;
    expect(current.expected, isTrue);
    expect(current.average, 3.75);
    expect(current.number, 3);
    expect(current.subjects.firstWhere((s) => s.key == 'idaf').counted, isFalse);
  });

  test('gives other schools no calculated overall number and no half-grade rounding', () {
    final group = buildGradeGroups([_exam('Deutsch', '2026-09-03', 5.2)], [], _other).single;
    expect(group.semesters.single.average, isNull);
    expect(group.semesters.single.subjects.single.grade, 5.2);
    expect(headlineAverage(group, group.semesters.single).value, isNull);
  });

  test('files a grade under the class of its course before anything else', () {
    final reports = [_report('BW23a', 2025, 1, {'Deutsch': 5}), _report('IN23a', 2025, 1, {'Englisch': 5})];
    final groups = buildGradeGroups([_exam('Technik und Umwelt', '2026-09-03', 5, classNames: ['BW23a']), _exam('Englisch', '2026-09-03', 5, classNames: ['BW23a'])], reports, _bbb);
    String of(String subject) => groups.firstWhere((g) => g.semesters.any((s) => s.subjects.any((x) => x.name == subject && x.rows.isNotEmpty))).className;
    expect(of('Technik und Umwelt'), 'BW23a');
    expect(of('Englisch'), 'BW23a');
  });

  test('matches course classes exactly, from lists, or by a changed letter', () {
    final groups = {
      'bm': [_report('BM24f', 2025, 1, {})],
      'in': [_report('IN23a', 2025, 1, {}), _report('IN23d', 2025, 2, {})],
      'bh': [_report('bh_bmlt25b', 2025, 1, {})],
    };
    expect(groupOfClasses(['BM24e'], groups), 'bm');
    expect(groupOfClasses(['IN23a', 'IB23b', 'IN23c'], groups), 'in');
    expect(groupOfClasses(['BH_BMLT25A'], groups), 'bh');
    expect(groupOfClasses(['IN23z'], groups), 'in');
    expect(groupOfClasses(['XY99a'], groups), isNull);
    expect(groupOfClasses([], groups), isNull);
  });

  test('assigns subjects to their class through the reports', () {
    final reports = [_report('BM23d', 2025, 1, {'Deutsch': 5}), _report('IN23a', 2025, 1, {'Sport': 5})];
    final groups = buildGradeGroups([_exam('Deutsch', '2026-09-03', 5), _exam('Sport', '2026-09-03', 5)], reports, _bbb);
    String of(String subject) => groups.firstWhere((g) => g.semesters.any((s) => s.subjects.any((x) => x.name == subject && x.rows.isNotEmpty))).className;
    expect(of('Deutsch'), 'BM23d');
    expect(of('Sport'), 'IN23a');
  });

  test('uses the class in a name when the reports do not know the subject', () {
    final reports = [_report('BM23d', 2025, 1, {'Deutsch': 5}), _report('IN23a', 2025, 1, {'Sport': 5})];
    final groups = buildGradeGroups([_exam('Neues Fach', '2026-09-03', 5, name: 'BM23d - Test'), _exam('Modul 210 - Cloud IN2023-1A', '2026-09-03', 6)], reports, _bbb);
    expect(groups.firstWhere((g) => g.className == 'BM23d').semesters.last.subjects.map((s) => s.name), ['Neues Fach']);
    expect(groups.firstWhere((g) => g.className == 'IN23a').semesters.last.subjects.map((s) => s.name), ['210 Cloud']);
  });

  test('keeps what cannot be placed as other subjects, last', () {
    final reports = [_report('BM23d', 2025, 1, {'Deutsch': 5}), _report('IN23a', 2025, 1, {'Sport': 5})];
    expect(buildGradeGroups([_exam('Unbekannt', '2026-09-03', 5)], reports, _bbb).last.key, kOtherGroup);
  });

  test('averages all semesters from those that have a number', () {
    final group = buildGradeGroups([], [_report('BM23d', 2024, 1, {'Deutsch': 5}, 4), _report('BM23d', 2024, 2, {'Deutsch': 5}, 5), _report('BM23d', 2025, 1, {'Deutsch': 5})], _bbb).single;
    expect(allSemestersAverage(group), 4.5);
    expect(headlineAverage(group, null).value, 4.5);
  });

  test('prints averages the way the Zeugnis does', () {
    expect(oneDecimal(4.25), '4.3');
    expect(oneDecimal(4.625), '4.6');
    expect(buildGradeGroups([], [], _bbb), isEmpty);
  });
}
