import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';
import 'package:schuly_api/schuly_api.dart';

import '../../domain/absence_rows.dart';
import '../../domain/grade_math.dart';
import '../../domain/grade_report.dart';
import '../../l10n/app_localizations.dart';
import '../../services/reported_absences.dart';
import '../../services/school_data_service.dart';
import '../absences/absence_detail_sheet.dart';
import '../core/dates.dart';
import '../core/theme/schuly_theme.dart';
import '../core/ui/kit.dart';
import '../core/ui/motion.dart';
import '../core/ui/now_ticker.dart';
import '../dashboard/dashboard_scope.dart';
import '../dashboard/tab_requests.dart';
import '../grades/grade_chart.dart';
import '../grades/grade_data.dart';
import '../grades/grade_detail_sheet.dart';
import '../timetable/day_schedule.dart';
import '../timetable/day_timeline.dart';

/// The newest graded exams, at most [kHomeMaxItems].
List<ExamDto> latestGradedExams(SchoolDataService svc, {int limit = kHomeMaxItems}) {
  final mine = svc.myGradesByExam;
  final graded = svc.exams.where((e) => isGradedScore(mine[e.id]?.score)).toList()
    ..sort((a, b) {
      final da = examDay(a), db = examDay(b);
      if (da == null) return db == null ? 0 : 1;
      if (db == null) return -1;
      return db.compareTo(da);
    });
  return graded.take(limit).toList();
}

/// What comes after today: tests and events from tomorrow on, and holidays not yet over, at most [kHomeMaxItems].
List<AgendaEntryDto> comingUp(Iterable<AgendaEntryDto> agenda, DateTime now, {int limit = kHomeMaxItems}) {
  final today = DateTime(now.year, now.month, now.day);
  final out = agenda.where((a) {
    final start = dayOf(a.date);
    return switch (a.entryType) {
      AgendaEntryType.test || AgendaEntryType.event => start.isAfter(today),
      AgendaEntryType.holiday => !dayOf(a.endDate ?? a.date).isBefore(today),
      _ => false,
    };
  }).toList()
    ..sort((a, b) => a.date.compareTo(b.date));
  return out.take(limit).toList();
}

/// The day Home shows: today while lessons are left, and after the last one the next day with any, up to a week ahead.
DateTime homeDay(Iterable<AgendaEntryDto> agenda, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final lessons = agenda.where((a) => a.entryType != AgendaEntryType.holiday).toList();
  if (lessons.any((a) => sameDay(dayOf(a.date), today) && (a.endDate ?? a.date.add(kFallbackLessonDuration)).isAfter(now))) return today;
  final ahead = [for (final a in lessons) if (dayOf(a.date).isAfter(today) && dayOf(a.date).difference(today).inDays <= 7) dayOf(a.date)]..sort();
  return ahead.firstOrNull ?? today;
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  // This page is const in the dashboard, so its parent rebuilding does not reach it.
  @override
  void initState() {
    super.initState();
    SchoolDataService.instance.addListener(_changed);
    ReportedAbsences.instance.addListener(_changed);
  }

  @override
  void dispose() {
    SchoolDataService.instance.removeListener(_changed);
    ReportedAbsences.instance.removeListener(_changed);
    super.dispose();
  }

  void _changed() => setState(() {});

  @override
  Widget build(BuildContext context) => NowTicker(builder: (context, now) => _content(context, now));

  Widget _content(BuildContext context, DateTime now) {
    final t = AppLocalizations.of(context)!;
    final dates = Dates(context);
    final svc = SchoolDataService.instance;
    final tokens = context.tokens;
    final today = DateTime(now.year, now.month, now.day);

    final day = homeDay(svc.agenda, now);
    final entries = svc.agenda.where((a) => a.entryType != AgendaEntryType.holiday && sameDay(dayOf(a.date), day)).toList()..sort((a, b) => a.date.compareTo(b.date));

    final holiday = svc.agenda.where((a) => a.entryType == AgendaEntryType.holiday && !dayOf(a.date).isAfter(today) && !dayOf(a.endDate ?? a.date).isBefore(today)).firstOrNull;

    final names = subjectNames(svc);
    final grades = latestGradedExams(svc);
    final group = gradeGroups(svc).firstOrNull;
    final semester = group?.semesters.lastOrNull;
    final average = group == null ? null : headlineAverage(group, semester).value;
    final trend = semester == null ? const <double>[] : averageTrend(semester);
    // Only what the student has to see to: what is upcoming or waits for someone else is on the Absences tab, and so are
    // delays, which nobody can hand in an excuse for later.
    final unexcused = [for (final r in absenceRowsNow()) if (r.absence != null && !r.isDelay && const {RowState.needsExcuse, RowState.unexcused, RowState.rejected}.contains(r.state)) r];
    final upcoming = comingUp(svc.agenda, now);

    final firstName = svc.me?.firstName.trim().isNotEmpty == true ? svc.me!.firstName.trim() : DashboardScope.maybeOf(context)?.userName?.split(' ').first;
    final hour = now.hour;
    final greeting = hour < 5 || hour >= 18 ? t.homeGreetingEvening(firstName ?? '') : (hour < 12 ? t.homeGreetingMorning(firstName ?? '') : t.homeGreetingAfternoon(firstName ?? ''));
    final greetingText = firstName == null || firstName.isEmpty ? greeting.replaceAll(RegExp(r',\s*$'), '') : greeting;

    final typography = context.theme.typography;

    // What needs doing comes right after the day, as on the web.
    final sections = <List<Widget>>[
      if (entries.isEmpty)
        // A day without lessons is one line, not a section.
        [
          FTileGroup(children: [
            FTile(title: Text(holiday?.title ?? t.homeNoLessons), details: Text(t.homeTimetableLink), suffix: chevron(), onPress: () => TabRequests.request(DashboardTab.timetable)),
          ]),
        ]
      else
        [
          SectionHead(sameDay(day, today) ? t.homeToday : dates.dayLong(day), link: t.homeTimetableLink, onLink: () => TabRequests.request(DashboardTab.timetable), top: 0),
          DayTimeline(entries: entries, now: now, isToday: sameDay(day, today), compact: true, foldPast: true),
        ],
      [
        if (unexcused.isNotEmpty) ...[
          SectionHead(t.homeUnexcused, link: t.homeAllAbsences, onLink: () => TabRequests.request(DashboardTab.absences)),
          FTileGroup(
            divider: FItemDivider.full,
            children: [
              for (final r in unexcused.take(kHomeMaxItems)) _absenceTile(context, t, dates, r),
            ],
          ),
        ],
      ],
      [
        SectionHead(t.homeNewGrades, link: t.homeAllGrades, onLink: () => TabRequests.request(DashboardTab.grades)),
        if (grades.isEmpty)
          EmptyNote(t.gradesEmpty)
        else
          FTileGroup(
            divider: FItemDivider.full,
            children: [
              if (average != null)
                FTile.raw(
                  onPress: () => TabRequests.request(DashboardTab.grades),
                  child: Row(
                    children: [
                      CountTo(average, format: oneDecimal, style: typography.body.xl4.copyWith(fontWeight: FontWeight.w600, letterSpacing: -1.4)),
                      const SizedBox(width: 12),
                      Expanded(child: Text(t.gradesAverage, style: typography.body.xs.copyWith(color: context.theme.colors.mutedForeground))),
                      if (trend.length > 1) Sparkline(trend, width: 104, height: 40),
                    ],
                  ),
                ),
              for (final e in grades)
                FTile(
                  title: Text(e.name),
                  subtitle: Text([if (names[e.classId] != null) subjectLabel(names[e.classId]!), if (examDay(e) != null) dates.dayMonth(examDay(e)!)].join(' · ')),
                  suffix: GradePill(svc.myGradesByExam[e.id]?.score),
                  onPress: () => showGradeDetail(context, e),
                ),
            ],
          ),
      ],
      [
        SectionHead(t.homeComingUp),
        if (upcoming.isEmpty)
          EmptyNote(t.homeNothingComing)
        else
          FTileGroup(
            divider: FItemDivider.full,
            children: [for (final a in upcoming) _comingTile(context, t, dates, a, today, tokens)],
          ),
      ],
    ];

    return PageList(
      onRefresh: () => Future.wait([svc.refresh(), ReportedAbsences.instance.load()]),
      children: [
        PageTitle(greetingText, second: dates.dayLong(now), bottom: entries.isEmpty ? 20 : 28),
        for (final (i, section) in sections.indexed) RiseIn(order: i, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: section)),
      ],
    );
  }

  FTile _absenceTile(BuildContext context, AppLocalizations t, Dates dates, AbsenceRow row) => FTile(
        prefix: DateTile(weekday: dates.weekdayShort(row.from), day: row.from.day),
        title: Text(absenceTitle(t, row.absence!)),
        subtitle: absenceStatusLabel(context, row),
        suffix: chevron(),
        onPress: () => showAbsenceDetail(context, row.absence!),
      );

  FTile _comingTile(BuildContext context, AppLocalizations t, Dates dates, AgendaEntryDto a, DateTime today, SchulyTokens tokens) {
    final start = a.date.toLocal();
    final typography = context.theme.typography;
    final String kind;
    final Color color;
    final String sub;
    switch (a.entryType) {
      case AgendaEntryType.holiday:
        final days = dayOf(a.date).difference(today).inDays;
        kind = days <= 0 ? t.homeHolidayNow : t.homeInDays(days);
        color = tokens.calendarHoliday;
        final end = a.endDate?.toLocal();
        sub = end == null || sameDay(dayOf(end), dayOf(start)) ? dates.full(start) : '${dates.full(start)} – ${dates.full(end)}';
      case AgendaEntryType.event:
        kind = t.entryTypeEvent;
        color = tokens.calendarEvent;
        sub = [dates.hm(start), a.place].whereType<String>().where((s) => s.isNotEmpty).join(' · ');
      default:
        kind = t.entryTypeTest;
        color = tokens.calendarTest;
        sub = [dates.hm(start), a.place].whereType<String>().where((s) => s.isNotEmpty).join(' · ');
    }
    return FTile(
      prefix: DateTile(weekday: dates.weekdayShort(start), day: start.day),
      title: Text(a.title.isNotEmpty ? a.title : kind),
      subtitle: Text(sub),
      details: Text(kind, style: typography.body.xs2.copyWith(fontWeight: FontWeight.w500, color: color)),
    );
  }
}
