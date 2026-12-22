import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:schuly/domain/grade_report.dart';
import 'package:schuly/l10n/app_localizations.dart';
import 'package:schuly/ui/core/theme/schuly_theme.dart';
import 'package:schuly/ui/grades/grade_chart.dart';
import 'package:schuly_api/schuly_api.dart';

ExamGrade _row(String name, double score) => ExamGrade(
      exam: ExamDto((b) => b
        ..id = name
        ..name = name
        ..classAverage = 4.5),
      subject: 'Maths',
      date: DateTime(2026, 11, 3),
      score: score,
      weighting: 1,
      schoolId: null,
    );

void main() {
  testWidgets('a subject unfolds its exams, and an exam opens from there', (tester) async {
    final rows = [_row('Functions', 3.75), _row('Vectors', 5)];
    final opened = <String>[];
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: const [...AppLocalizations.localizationsDelegates, ...FLocalizations.localizationsDelegates],
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => FTheme(data: buildSchulyTheme(Brightness.dark, AppAccent.schuly), child: child!),
      home: SingleChildScrollView(
        child: GradeChart(
          replay: 'a',
          onExam: (e) => opened.add(e.name),
          subjects: [SubjectResult(key: 'maths', name: 'Maths', grade: 4.5, marker: null, counted: true, rows: rows)..exact = 4.375],
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('Functions'), findsNothing);

    await tester.tap(find.text('Maths'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Functions'), findsOneWidget);
    await tester.tap(find.textContaining('Vectors'));
    expect(opened, ['Vectors']);

    await tester.tap(find.text('Maths'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Functions'), findsNothing);
  });

  test('the average trend ends on the semester average', () {
    ExamGrade on(int day, double score, String subject) => ExamGrade(exam: ExamDto((b) => b..name = ''..classAverage = 0), subject: subject, date: DateTime(2026, 9, day), score: score, weighting: 1, schoolId: null);
    final semester = buildGradeGroups([on(1, 4, 'A'), on(8, 6, 'B'), on(15, 5, 'A')], const [], (_) => true).single.semesters.single;
    final trend = averageTrend(semester);
    expect(trend.first, 4);
    expect(trend.length, 3);
    expect(trend.last, semester.average);
  });
}
