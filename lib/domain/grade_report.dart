import 'package:schuly_api/schuly_api.dart';

import 'grade_math.dart';

/// The web's grade-report.ts in Dart, so the app shows the same numbers: grades grouped by class (from the semester
/// reports), a subject is its weighted exam average rounded to the half under BBB's rules, the semester average is the
/// plain mean of the subjects without interdisciplinary work, and a real report always wins over anything calculated.

class ExamGrade {
  const ExamGrade({required this.exam, required this.subject, required this.date, required this.score, required this.weighting, required this.schoolId, this.classNames = const []});

  final ExamDto exam;
  final String subject;
  final DateTime? date;
  final double score;
  final double weighting;
  final String? schoolId;

  /// The school classes of the grade's course (e.g. BW23a), when the school says.
  final List<String> classNames;
}

class SubjectResult {
  SubjectResult({required this.key, required this.name, required this.grade, required this.marker, required this.counted, List<ExamGrade>? rows}) : rows = rows ?? [];

  final String key;
  final String name;

  /// The Zeugnis grade or the expected one; an unrounded average at schools whose rules aren't confirmed.
  double? grade;
  final String? marker;

  /// The weighted average of the exams themselves.
  double? exact;
  final bool counted;
  final List<ExamGrade> rows;
}

class SemesterResult {
  const SemesterResult({required this.key, required this.yearStart, required this.half, required this.number, required this.report, required this.expected, required this.average, required this.gradeCount, required this.subjects});

  final String key;
  final int yearStart;
  final int half;
  final int number;
  final SemesterReportDto? report;

  /// Calculated with BBB's rules because the report doesn't exist yet.
  final bool expected;
  final double? average;
  final int gradeCount;
  final List<SubjectResult> subjects;
}

class GradeGroup {
  const GradeGroup({required this.key, required this.className, required this.bbbRules, required this.semesters, required this.undated});

  final String key;

  /// The class from the newest report; empty for [kOtherGroup] and when there are no reports.
  final String className;
  final bool bbbRules;
  final List<SemesterResult> semesters;
  final List<ExamGrade> undated;
}

const kOtherGroup = 'other';
const _defaultGroup = 'all';

double halfGrade(double value) => (value * 2).round() / 2;

/// How the printed Zeugnis shows an average: 4.25 is 4.3 and 4.625 is 4.6.
String oneDecimal(double value) => ((value * 10 + 1e-9).round() / 10).toStringAsFixed(1);

double? weightedMean(Iterable<ExamGrade> rows) {
  final graded = rows.where((r) => isGradedScore(r.score));
  final weight = graded.fold<double>(0, (s, r) => s + r.weighting);
  return weight == 0 ? null : graded.fold<double>(0, (s, r) => s + r.score * r.weighting) / weight;
}

final _interdisciplinary = RegExp(r'^(idaf|idpa|interdisziplin)', caseSensitive: false);
bool countsInAverage(String subject, bool bbbRules) => !bbbRules || !_interdisciplinary.hasMatch(subject.trim());

double? meanOf(List<double> grades) => grades.isEmpty ? null : grades.reduce((a, b) => a + b) / grades.length;

({int yearStart, int half}) semesterOfDate(DateTime d) => (yearStart: d.month >= 8 ? d.year : d.year - 1, half: d.month >= 8 || d.month == 1 ? 1 : 2);

/// The same subject is spelled differently in grades and reports: "Modul 294 - Frontend ... IN2023-1A" and "294 Frontend ...".
String subjectKey(String name) {
  final text = name.trim().toLowerCase();
  final module = RegExp(r'^(?:modul\s*)?(\d{3})\b').firstMatch(text);
  if (module != null) return 'module:${module[1]}';
  if (RegExp(r'^idaf\b').hasMatch(text) || RegExp(r'^interdisziplin\S* arbeiten in den f').hasMatch(text)) return 'idaf';
  return text.replaceAll(RegExp(r'\s+'), ' ');
}

String subjectLabel(String name) => name
    .trim()
    .replaceAllMapped(RegExp(r'^modul\s*(\d{3})\s*-?\s*', caseSensitive: false), (m) => '${m[1]} ')
    .replaceAll(RegExp(r'\s+[A-Z]{2,}\d{2,4}-\w+$'), '');

String _semesterKey(int yearStart, int half) => '$yearStart-$half';

class _Candidate {
  const _Candidate(this.group, this.semester, this.graded);
  final String group;
  final String semester;
  final bool graded;
}

/// The report group of the class a course is taught to: an exact class name first, else the one group whose class differs only in
/// the trailing letter (classes get relettered between years, BM24e → BM24f).
String? groupOfClasses(List<String> classNames, Map<String, List<SemesterReportDto>> groups) {
  String norm(String name) => name.trim().toLowerCase();
  String stem(String name) => norm(name).replaceFirstMapped(RegExp(r'(\d)[a-z]$'), (m) => m[1]!);
  final wanted = classNames.map(norm).where((n) => n.isNotEmpty).toList();
  if (wanted.isEmpty) return null;
  List<String> matching(bool Function(String wanted, String report) same) => [
    for (final e in groups.entries)
      if (e.value.any((r) => r.className.isNotEmpty && wanted.any((w) => same(w, norm(r.className))))) e.key,
  ];
  final exact = matching((w, c) => w == c);
  if (exact.isNotEmpty) return exact.first;
  final near = matching((w, c) => stem(w) == stem(c));
  return near.length == 1 ? near.first : null;
}

/// Only reports know which subject belongs to which class: the same subject in the same semester, else the latest.
_Candidate? _pickReportMatch(List<_Candidate> candidates, String? semester) {
  final same = candidates.where((c) => c.semester == semester).toList();
  final pool = [...(same.isNotEmpty ? same : candidates)]
    ..sort((a, b) {
      final graded = (b.graded ? 1 : 0) - (a.graded ? 1 : 0);
      return graded != 0 ? graded : b.semester.compareTo(a.semester);
    });
  return pool.firstOrNull;
}

List<GradeGroup> buildGradeGroups(List<ExamGrade> grades, List<SemesterReportDto> reports, bool Function(String? schoolId) usesBbbRules) {
  final reportGroups = <String, List<SemesterReportDto>>{};
  for (final r in reports) {
    reportGroups.putIfAbsent('${r.schoolUserId ?? ''}|${r.programCode}', () => []).add(r);
  }

  final bySubject = <String, List<_Candidate>>{};
  reportGroups.forEach((group, list) {
    for (final r in list) {
      for (final s in r.subjects ?? const <SemesterSubjectGradeDto>[]) {
        bySubject.putIfAbsent(subjectKey(s.subjectName), () => []).add(_Candidate(group, _semesterKey(r.schoolYearStart, r.semesterHalf), s.grade != null));
      }
    }
  });

  String? classHint(ExamGrade g) {
    final text = '${g.exam.name} ${g.subject}'.toLowerCase();
    final code = RegExp(r'\b([A-Z]{2,})\d{2,4}-\w+$').firstMatch(g.subject.trim())?[1]?.toLowerCase();
    for (final e in reportGroups.entries) {
      if (e.value.any((r) => r.className.isNotEmpty && text.contains(r.className.toLowerCase()))) return e.key;
      if (code != null && e.value.any((r) => r.className.toLowerCase().startsWith(code))) return e.key;
    }
    return null;
  }

  final placed = <String, List<({String? semester, ExamGrade row})>>{};
  for (final g in grades) {
    final dated = g.date == null ? null : semesterOfDate(g.date!);
    final semester = dated == null ? null : _semesterKey(dated.yearStart, dated.half);
    final match = _pickReportMatch(bySubject[subjectKey(g.subject)] ?? const [], semester);
    final group = groupOfClasses(g.classNames, reportGroups) ?? match?.group ?? classHint(g) ?? (reportGroups.isEmpty ? _defaultGroup : reportGroups.length == 1 ? reportGroups.keys.first : kOtherGroup);
    placed.putIfAbsent(group, () => []).add((semester: semester ?? match?.semester, row: g));
  }

  final result = <GradeGroup>[];
  for (final key in {...reportGroups.keys, ...placed.keys}) {
    final list = reportGroups[key] ?? const <SemesterReportDto>[];
    final entries = placed[key] ?? const [];
    // What couldn't be placed in a class isn't a Zeugnis, so nothing is predicted for it.
    final bbbRules = key != kOtherGroup && (entries.isNotEmpty ? entries.any((e) => usesBbbRules(e.row.schoolId)) : usesBbbRules(null));
    final ordered = {
      ...list.map((r) => _semesterKey(r.schoolYearStart, r.semesterHalf)),
      for (final e in entries)
        if (e.semester != null) e.semester!,
    }.toList()
      ..sort();
    List<int> parse(String k) => k.split('-').map(int.parse).toList();
    // Numbered within school years, as a Zeugnis is.
    final firstYear = parse(ordered.firstOrNull ?? '0-1')[0];

    final semesters = [
      for (final semester in ordered)
        () {
          final [yearStart, half] = parse(semester);
          final report = list.where((r) => _semesterKey(r.schoolYearStart, r.semesterHalf) == semester).firstOrNull;
          final rows = [for (final e in entries) if (e.semester == semester) e.row];
          final subjects = <String, SubjectResult>{};
          for (final s in report?.subjects ?? const <SemesterSubjectGradeDto>[]) {
            final name = subjectLabel(s.subjectName);
            subjects[subjectKey(s.subjectName)] = SubjectResult(key: subjectKey(s.subjectName), name: name, grade: s.grade, marker: s.marker, counted: countsInAverage(name, bbbRules));
          }
          for (final row in rows) {
            final id = subjectKey(row.subject);
            final name = subjectLabel(row.subject);
            subjects.putIfAbsent(id, () => SubjectResult(key: id, name: name, grade: null, marker: null, counted: countsInAverage(name, bbbRules))).rows.add(row);
          }
          for (final s in subjects.values) {
            s.exact = weightedMean(s.rows);
            if (s.grade == null && s.marker == null && s.exact != null) s.grade = bbbRules ? halfGrade(s.exact!) : s.exact;
          }
          final counted = [for (final s in subjects.values) if (s.counted && s.grade != null) s.grade!];
          final expected = report == null && bbbRules && rows.isNotEmpty;
          return SemesterResult(
            key: semester,
            yearStart: yearStart,
            half: half,
            number: (yearStart - firstYear) * 2 + half,
            report: report,
            expected: expected,
            average: report != null ? report.gradeAverage : (expected ? meanOf(counted) : null),
            gradeCount: rows.where((r) => isGradedScore(r.score)).length,
            subjects: subjects.values.toList(),
          );
        }(),
    ];

    final latest = ([...list]..sort((a, b) => _semesterKey(b.schoolYearStart, b.semesterHalf).compareTo(_semesterKey(a.schoolYearStart, a.semesterHalf)))).firstOrNull;
    result.add(GradeGroup(
      key: key,
      className: key == kOtherGroup ? '' : (latest?.className ?? ''),
      bbbRules: bbbRules,
      semesters: semesters,
      undated: [for (final e in entries) if (e.semester == null) e.row],
    ));
  }

  // The newest class first; "Other subjects" is what couldn't be placed, so it stays last.
  String newest(GradeGroup g) => g.semesters.lastOrNull?.key ?? '';
  return result
    ..sort((a, b) {
      final other = (a.key == kOtherGroup ? 1 : 0) - (b.key == kOtherGroup ? 1 : 0);
      return other != 0 ? other : newest(b).compareTo(newest(a));
    });
}

enum GradeCase { bbb, reportsAverage, reportsNoAverage, noReports, none }

GradeCase chooseGradeCase(GradeGroup? group) {
  if (group == null) return GradeCase.none;
  final hasGrades = group.undated.any((r) => isGradedScore(r.score)) || group.semesters.any((s) => s.gradeCount > 0);
  final hasReports = group.semesters.any((s) => s.report != null);
  if (!hasGrades && !hasReports) return GradeCase.none;
  if (group.bbbRules) return GradeCase.bbb;
  if (!hasReports) return GradeCase.noReports;
  return group.semesters.any((s) => s.report?.gradeAverage != null) ? GradeCase.reportsAverage : GradeCase.reportsNoAverage;
}

double? allSemestersAverage(GradeGroup group) => meanOf([for (final s in group.semesters) if (s.average != null) s.average!]);

/// The headline number the web shows: [lastReport] is set when it quotes an earlier Zeugnis instead of this semester.
({double? value, SemesterResult? lastReport}) headlineAverage(GradeGroup group, SemesterResult? semester) {
  final gradeCase = chooseGradeCase(group);
  final quotable = gradeCase == GradeCase.bbb || gradeCase == GradeCase.reportsAverage;
  if (semester == null) return (value: quotable ? allSemestersAverage(group) : null, lastReport: null);
  if (semester.expected) return (value: semester.average, lastReport: null);
  if (semester.report != null) return (value: quotable ? semester.report!.gradeAverage : null, lastReport: null);
  if (gradeCase == GradeCase.reportsAverage) {
    final last = group.semesters.reversed.where((s) => s.key.compareTo(semester.key) < 0 && s.report?.gradeAverage != null).firstOrNull;
    return (value: last?.report?.gradeAverage, lastReport: last);
  }
  return (value: null, lastReport: null);
}

/// Subjects for "All semesters": each subject's exams across the class, shown as their average, else its latest grade.
List<SubjectResult> allSemesterSubjects(GradeGroup group) {
  final merged = <String, SubjectResult>{};
  for (final semester in group.semesters.reversed) {
    for (final s in semester.subjects) {
      final known = merged[s.key];
      if (known != null) {
        known.rows.addAll(s.rows);
      } else {
        merged[s.key] = SubjectResult(key: s.key, name: s.name, grade: s.grade, marker: s.marker, counted: s.counted, rows: [...s.rows]);
      }
    }
  }
  for (final s in undatedSubjects(group)) {
    merged.putIfAbsent(s.key, () => s);
  }
  for (final s in merged.values) {
    s.exact = weightedMean(s.rows);
    s.grade = s.exact ?? s.grade;
  }
  return merged.values.toList();
}

/// Subjects of the grades without a date: plain exam averages.
List<SubjectResult> undatedSubjects(GradeGroup group) {
  final subjects = <String, SubjectResult>{};
  for (final row in group.undated) {
    final name = subjectLabel(row.subject);
    subjects.putIfAbsent(name, () => SubjectResult(key: name, name: name, grade: null, marker: null, counted: countsInAverage(name, group.bbbRules))).rows.add(row);
  }
  for (final s in subjects.values) {
    s.exact = weightedMean(s.rows);
    s.grade = s.exact;
  }
  return subjects.values.toList();
}

/// How a semester's average moved with each day that brought grades, ending on [SemesterResult.average]. Empty for a
/// semester whose average comes from a real report, as nothing says how that one came about.
List<double> averageTrend(SemesterResult semester) {
  if (!semester.expected) return const [];
  final counted = [for (final s in semester.subjects) if (s.counted) [for (final r in s.rows) if (isGradedScore(r.score) && r.date != null) r]];
  final days = {for (final rows in counted) for (final r in rows) r.date!}.toList()..sort();
  return [
    for (final day in days)
      meanOf([
        for (final rows in counted)
          if (weightedMean(rows.where((r) => !r.date!.isAfter(day))) case final mean?) halfGrade(mean),
      ])!,
  ];
}
