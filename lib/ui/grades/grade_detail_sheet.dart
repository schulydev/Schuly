import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';
import 'package:schuly_api/schuly_api.dart';

import '../../domain/grade_math.dart';
import '../../domain/grade_scale.dart';
import '../../l10n/app_localizations.dart';
import '../../services/school_data_service.dart';
import '../core/dates.dart';
import '../core/theme/schuly_theme.dart';
import '../core/ui/kit.dart';
import '../core/ui/motion.dart';
import '../core/ui/sheet.dart';
import 'grade_data.dart';

/// Opens the grade detail sheet: the grade against the class, its weight, and what it does to the subject's
/// Zeugnis grade.
Future<void> showGradeDetail(BuildContext context, ExamDto exam) => showSchulySheet<void>(context, builder: (_) => GradeDetailSheet(exam: exam));

class GradeDetailSheet extends StatelessWidget {
  const GradeDetailSheet({super.key, required this.exam});

  final ExamDto exam;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final svc = SchoolDataService.instance;
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final dates = Dates(context);
    final grade = svc.myGradesByExam[exam.id];
    final score = grade?.score;
    final day = examDay(exam);
    final key = semesterKey(day);
    final subjectName = subjectNames(svc)[exam.classId] ?? t.gradesSubjectFallback;
    final siblings = svc.exams.where((e) => e.classId == exam.classId && semesterKey(examDay(e)) == key).toList();
    final now = subjectAverage(siblings.map((e) => svc.myGradesByExam[e.id]));
    final without = subjectAverage(siblings.where((e) => e.id != exam.id).map((e) => svc.myGradesByExam[e.id]));
    final weight = (grade?.weighting ?? 1).toDouble();
    final classAvg = isGradedScore(exam.classAverage) ? exam.classAverage : null;
    final graded = isGradedScore(score);

    final String comparison;
    if (!graded || classAvg == null) {
      comparison = graded ? t.gradeNoClassAverage : t.gradeNotGraded;
    } else {
      final diff = score! - classAvg;
      comparison = diff >= 0 ? t.gradeAboveClass(diff.toStringAsFixed(2)) : t.gradeBelowClass((-diff).toStringAsFixed(2));
    }

    final weightText = weight == 1 ? t.gradeWeightFull : (weight == 0.5 ? t.gradeWeightHalf : t.gradeWeightOther(_num(weight)));

    return SchulySheet(
      title: exam.name,
      subtitle: [subjectName, if (day != null) dates.full(day)].join(' · '),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 16),
            child: Row(
              children: [
                GradePill(score, large: true),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(comparison, style: typography.body.sm.copyWith(fontWeight: FontWeight.w500)),
                      if (classAvg != null) Text(t.gradeClassAverage(classAvg.toStringAsFixed(1)), style: typography.body.xs.copyWith(color: colors.mutedForeground)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (graded) _Comparison(you: score!, classAverage: classAvg, youLabel: t.gradeYou),
          if (exam.description?.isNotEmpty == true) Padding(padding: const EdgeInsets.only(top: 10), child: Text(exam.description!, style: typography.body.xs.copyWith(color: colors.mutedForeground))),
          const SizedBox(height: 14),
          FTileGroup(
            divider: FItemDivider.full,
            children: [
              _fact(context, t.gradeWeight, weightText),
              if (now != null) _fact(context, t.gradeSubjectNow(subjectName), t.gradeOnZeugnis(now.raw.toStringAsFixed(2), gradeLabel(now.grade))),
              if (graded && without != null) _fact(context, t.gradeWithout, t.gradeArrow(without.raw.toStringAsFixed(2), gradeLabel(without.grade))),
            ],
          ),
          if (graded && score! < 4 && now != null && without != null && without.grade > now.grade)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Callout(title: t.gradeBelowFourTitle, text: t.gradeBelowFourText(subjectName, gradeLabel(without.grade)), bad: true),
            ),
        ],
      ),
    );
  }

  static String _num(double w) => w == w.roundToDouble() ? w.toStringAsFixed(0) : w.toString();

  static FTile _fact(BuildContext context, String label, String value) => FTile(
        title: Text(label, style: context.theme.typography.body.xs.copyWith(color: context.theme.colors.mutedForeground, fontWeight: FontWeight.w400)),
        details: Text(value, style: context.theme.typography.body.sm.copyWith(fontWeight: FontWeight.w500, color: context.theme.colors.foreground)),
      );
}

/// You against the class on the grade line of the Grades tab: your dot runs to its grade past the class's ring.
class _Comparison extends StatelessWidget {
  const _Comparison({required this.you, required this.classAverage, required this.youLabel});

  final double you;
  final double? classAverage;
  final String youLabel;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final tokens = context.tokens;
    final typography = context.theme.typography;
    final scale = GradeScale.fitting([you, ?classAverage]);
    return SizedBox(
      height: 66,
      child: Entrance(
        duration: const Duration(milliseconds: 900),
        builder: (context, t) => LayoutBuilder(
          builder: (context, c) {
            // Room for half the largest mark at both ends.
            const inset = 9.0;
            double x(num g) => inset + scale.at(g) * (c.maxWidth - 2 * inset);
            final from = x(classAverage ?? GradeScale.pass);
            final at = from + (x(you) - from) * phase(t, 0.2, 1);
            const y = 32.0;
            return Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(left: inset, right: inset, top: y - 1, child: Container(height: 2, color: colors.foreground.withValues(alpha: 0.12))),
                Positioned(left: inset, width: x(4) - inset, top: y - 1, child: Container(height: 2, color: tokens.bad.withValues(alpha: 0.35))),
                Positioned(left: x(4) - 0.5, top: y - 7, child: Container(width: 1, height: 14, color: colors.mutedForeground.withValues(alpha: 0.6))),
                if (classAverage != null)
                  Positioned(left: x(classAverage!) - 5.5, top: y - 5.5, child: Container(width: 11, height: 11, decoration: BoxDecoration(shape: BoxShape.circle, color: tokens.card, border: Border.all(color: colors.mutedForeground, width: 2)))),
                Positioned(
                  left: at - 9,
                  top: y - 9,
                  child: Container(width: 18, height: 18, decoration: BoxDecoration(color: gradeDotColor(context, you), shape: BoxShape.circle, border: Border.all(color: tokens.card, width: 2.5))),
                ),
                Positioned(left: (at - 30).clamp(0, c.maxWidth - 60), width: 60, top: 4, child: Text(youLabel, textAlign: at < 30 ? TextAlign.left : (at > c.maxWidth - 30 ? TextAlign.right : TextAlign.center), style: typography.body.xs2.copyWith(fontWeight: FontWeight.w600, height: 1.2))),
                for (final g in scale.ticks) Positioned(top: 48, left: x(g) - 10, width: 20, child: Text('$g', textAlign: TextAlign.center, style: typography.body.xs2.copyWith(color: colors.mutedForeground))),
              ],
            );
          },
        ),
      ),
    );
  }
}
