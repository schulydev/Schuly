import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import '../../domain/grade_report.dart';
import '../../l10n/app_localizations.dart';
import '../../services/backbone/school_bundle.dart';
import '../../services/school_data_service.dart';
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
    // Only a number from an earlier Zeugnis needs saying which one; for the rest the headline names the semester.
    final label = headline.lastReport == null ? null : t.gradesLastZeugnis(options[headline.lastReport!.key] ?? '');
    final empty = chooseGradeCase(group) == GradeCase.none;

    String className(GradeGroup g) => g.key == kOtherGroup ? t.gradesOtherSubjects : g.className;

    final list = PageList(
      onRefresh: svc.refresh,
      children: [
        PageTitle(
          t.tabGrades,
          second: empty ? null : options[key],
          options: [if (!empty) for (final e in options.entries) (label: e.value, selected: e.key == key, onPick: () => setState(() => _semesterKey = e.key))],
          bottom: 16,
        ),
        if (empty)
          EmptyNote(t.gradesEmpty)
        else ...[
          if (headline.value != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 20),
              child: RiseIn(child: GradeSummary(average: headline.value!, label: label, trend: semester == null ? const [] : averageTrend(semester))),
            ),
          RiseIn(order: 1, child: GradeChart(subjects: subjects, replay: '${group?.key}|$key', onExam: (e) => showGradeDetail(context, e))),
          if (svc.notOffered(BundleSection.reports)) NotOfferedNote(t.reportsNotOfferedDetail),
        ],
      ],
    );
    if (groups.length < 2) return list;
    return Stack(
      children: [
        Positioned.fill(child: list),
        // In the top bar, level with the school button.
        Positioned(
          right: kGutter,
          top: MediaQuery.paddingOf(context).top - kTopBar + 8,
          child: PickMenu(
            end: true,
            options: [
              for (final g in groups)
                (
                  label: className(g),
                  selected: g.key == group!.key,
                  onPick: () => setState(() {
                        _groupKey = g.key;
                        _semesterKey = null;
                      }),
                ),
            ],
            builder: (context, toggle) => BarButton(label: className(group!), trailing: FLucideIcons.chevronDown, onPress: toggle),
          ),
        ),
      ],
    );
  }
}

/// The semester's average and its way there. Whether a subject passes is on the subject itself, right below.
class GradeSummary extends StatelessWidget {
  const GradeSummary({super.key, required this.average, required this.trend, this.label});

  final double average;
  final List<double> trend;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final typography = context.theme.typography;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (label != null) Text(label!, style: typography.body.xs.copyWith(color: context.theme.colors.mutedForeground)),
        Row(
          spacing: 20,
          children: [
            CountTo(average, format: oneDecimal, style: typography.body.xl6.copyWith(fontSize: 60, fontWeight: FontWeight.w600, letterSpacing: -3)),
            if (trend.length > 1) Expanded(child: LayoutBuilder(builder: (context, box) => Sparkline(trend, width: box.maxWidth, height: 56))),
          ],
        ),
      ],
    );
  }
}
