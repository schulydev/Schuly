import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import '../../domain/grade_report.dart';
import '../../l10n/app_localizations.dart';
import '../../services/backbone/school_bundle.dart';
import '../../services/school_data_service.dart';
import '../core/theme/schuly_theme.dart';
import '../core/ui/kit.dart';
import '../core/ui/motion.dart';
import 'grade_chart.dart';
import 'grade_data.dart';
import 'grade_detail_sheet.dart';

class GradesPage extends StatefulWidget {
  const GradesPage({super.key});

  @override
  State<GradesPage> createState() => _GradesPageState();
}

class _GradesPageState extends State<GradesPage> {
  String? _groupKey;
  String? _semesterKey;

  // This page is const in the dashboard, so its parent rebuilding does not reach it.
  @override
  void initState() {
    super.initState();
    SchoolDataService.instance.addListener(_onDataChanged);
  }

  @override
  void dispose() {
    SchoolDataService.instance.removeListener(_onDataChanged);
    super.dispose();
  }

  void _onDataChanged() => setState(() {});

  static const _all = 'all';
  static const _noDate = 'none';

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final svc = SchoolDataService.instance;
    final groups = gradeGroups(svc, unnamed: t.gradesSubjectFallback);
    final group = groups.where((g) => g.key == _groupKey).firstOrNull ?? groups.firstOrNull;

    // The web's options: the class's semesters newest first, "Alle Semester", then "Kein Datum" when undated grades exist.
    final semesters = group?.semesters.reversed.toList() ?? const <SemesterResult>[];
    final options = <String, String>{
      for (final s in semesters) s.key: t.semesterNumbered(s.number, '${s.yearStart}/${((s.yearStart + 1) % 100).toString().padLeft(2, '0')}'),
      _all: t.gradesAllSemesters,
      if (group?.undated.isNotEmpty ?? false) _noDate: t.gradesNoDate,
    };
    final key = options.containsKey(_semesterKey) ? _semesterKey! : (semesters.firstOrNull?.key ?? ((group?.undated.isNotEmpty ?? false) ? _noDate : _all));
    final semester = semesters.where((s) => s.key == key).firstOrNull;
    final subjects = [...(group == null ? const <SubjectResult>[] : key == _all ? allSemesterSubjects(group) : key == _noDate ? undatedSubjects(group) : semester!.subjects)];
    // The weakest subject first, as on the web: it is the one to look at.
    double rank(SubjectResult s) => s.exact ?? s.grade ?? double.infinity;
    subjects.sort((a, b) {
      final by = rank(a).compareTo(rank(b));
      return by != 0 ? by : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    final headline = group == null || key == _noDate ? (value: null, lastReport: null) : headlineAverage(group, semester);
    final below = [for (final s in subjects) if (s.counted && (s.grade ?? 6) < 4) s.name];
    // Only a number from an earlier Zeugnis needs saying which one; for the rest the headline names the semester.
    final label = headline.lastReport == null ? null : t.gradesLastZeugnis(options[headline.lastReport!.key] ?? '');
    final empty = chooseGradeCase(group) == GradeCase.none;

    Future<void> pickPeriod() async {
      final picked = await pickFromSheet<String>(context, title: t.tabGrades, value: key, options: [for (final e in options.entries) (e.key, e.value)]);
      if (picked != null && mounted) setState(() => _semesterKey = picked);
    }

    return PageList(
      onRefresh: svc.refresh,
      children: [
        PageTitle(t.tabGrades, second: empty ? null : options[key], onSecond: options.length > 1 && !empty ? pickPeriod : null, bottom: groups.length > 1 ? 16 : 20),
        if (groups.length > 1)
          Padding(
            padding: const EdgeInsets.only(bottom: 20),
            child: Segmented<String>(
              value: group!.key,
              onChange: (k) => setState(() {
                _groupKey = k;
                _semesterKey = null;
              }),
              segments: [for (final g in groups) (g.key, g.key == kOtherGroup ? t.gradesOtherSubjects : '${t.gradesClass} ${g.className}')],
            ),
          ),
        if (empty)
          EmptyNote(t.gradesEmpty)
        else ...[
          RiseIn(child: GradeSummary(average: headline.value, below: below, label: label, trend: semester == null ? const [] : averageTrend(semester))),
          const SizedBox(height: 20),
          RiseIn(order: 1, child: GradeChart(subjects: subjects, replay: '${group?.key}|$key', onExam: (e) => showGradeDetail(context, e))),
          if (svc.notOffered(BundleSection.reports)) NotOfferedNote(t.reportsNotOfferedDetail),
        ],
      ],
    );
  }
}

/// The semester at a glance: the average with its way through the semester, and whether every subject passes. Without
/// an average to show (a school whose rules aren't confirmed) only the latter.
class GradeSummary extends StatelessWidget {
  const GradeSummary({super.key, required this.average, required this.below, required this.trend, this.label});

  final double? average;
  final List<String> below;
  final List<double> trend;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final colors = context.theme.colors;
    final tokens = context.tokens;
    final typography = context.theme.typography;
    final avg = average;
    final ok = below.isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (label != null) Text(label!, style: typography.body.xs.copyWith(color: colors.mutedForeground)),
        Row(
          children: [
            if (avg != null) ...[
              CountTo(avg, format: oneDecimal, style: typography.body.xl6.copyWith(fontSize: 60, fontWeight: FontWeight.w600, letterSpacing: -3)),
              const SizedBox(width: 16),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(ok ? t.gradesOnTrack : t.gradesBelowFour(below.length), style: typography.body.md.copyWith(fontWeight: FontWeight.w600, color: ok ? tokens.good : tokens.bad)),
                  Text(ok ? t.gradesOnTrackDetail : below.join(', '), maxLines: 2, overflow: TextOverflow.ellipsis, style: typography.body.xs.copyWith(color: colors.mutedForeground)),
                ],
              ),
            ),
            if (trend.length > 1) Padding(padding: const EdgeInsets.only(left: 12), child: Sparkline(trend, width: 92, height: 44)),
          ],
        ),
      ],
    );
  }
}
