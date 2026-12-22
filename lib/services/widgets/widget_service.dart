import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:home_widget/home_widget.dart';

import '../../domain/grade_report.dart';
import '../../l10n/app_localizations.dart';
import '../../ui/grades/grade_data.dart';
import '../../ui/home/home_page.dart';
import '../active_account_service.dart';
import '../backbone/school_backbone.dart';
import '../school_data_service.dart';
import '../theme_service.dart';
import '../../utils/device_strings.dart';
import 'widget_snapshot.dart';

/// The shared storage group of the iOS widgets; the key the snapshot is saved under on both platforms.
const String kWidgetAppGroup = 'group.com.schuly.app';
const String kWidgetSnapshotKey = 'snapshot';

/// The widgets to reload after a new snapshot: the Android receivers (qualified, the same for both flavors) and the iOS kinds.
const List<String> kAndroidWidgetReceivers = [
  'com.schuly.app.widgets.TodayWidgetReceiver',
  'com.schuly.app.widgets.LessonWidgetReceiver',
  'com.schuly.app.widgets.GradesWidgetReceiver',
  'com.schuly.app.widgets.AverageWidgetReceiver',
  'com.schuly.app.widgets.UpcomingWidgetReceiver',
  'com.schuly.app.widgets.CountdownWidgetReceiver',
  'com.schuly.app.widgets.StudentIdWidgetReceiver',
  'com.schuly.app.widgets.ActionWidgetReceiver',
  'com.schuly.app.widgets.ActionsWidgetReceiver',
];
const List<String> kIosWidgetKinds = ['SchulyToday', 'SchulyGrades', 'SchulyUpcoming', 'SchulyStudentId', 'SchulyActions', 'SchulyLockLesson', 'SchulyLockAverage'];

/// The texts the native widgets need at run time, in the device language.
Map<String, String> widgetStrings(AppLocalizations t) => {
      'now': t.timelineNow,
      'next': t.widgetNext,
      'today': t.homeToday,
      'tomorrow': t.widgetTomorrow,
      'nextSchoolDay': t.widgetNextSchoolDay,
      'noLessons': t.widgetNoLessons,
      'holidays': t.widgetHolidays,
      'holidayUntil': t.widgetHolidayUntil('{date}'),
      'openSchuly': t.widgetOpenSchuly,
      'minLeft': t.widgetMinLeft('{n}'),
      'inMin': t.widgetInMin('{n}'),
      'until': t.timelineUntil('{time}'),
      'done': t.widgetDone,
      'semesterAverage': t.gradesAverage,
      'noGrades': t.widgetNoGrades,
      'nothingComing': t.homeNothingComing,
      'daysLeft0': t.widgetDaysLeft0,
      'daysLeft1': t.widgetDaysLeft1,
      'daysLeftN': t.widgetDaysLeftN('{n}'),
      'test': t.entryTypeTest,
      'event': t.entryTypeEvent,
      'holiday': t.widgetHolidays,
      'studentId': t.studentIdTitle,
      'authenticator': t.authenticatorTitle,
      'reportAbsence': t.absenceReportTitle,
      'timetable': t.tabTimetable,
      'breakLabel': t.widgetBreak,
      'lunchBreak': t.widgetLunchBreak,
      'newGrades': t.widgetNewGrades,
    };

/// Works the snapshot input out of what the app holds, or null when there is no signed-in data to show.
WidgetSnapshotInput? collectWidgetInput(SchoolDataService svc, DateTime now, AppLocalizations t, String locale) {
  final me = svc.me;
  if (me == null) return null;
  final active = ActiveAccountService.instance.active;
  final accent = ThemeService.instance.accent;

  final group = gradeGroups(svc, unnamed: t.gradesSubjectFallback).firstOrNull;
  final semester = group?.semesters.lastOrNull;
  final subjects = [...?semester?.subjects];
  double rank(SubjectResult s) => s.exact ?? s.grade ?? double.infinity;
  subjects.sort((a, b) {
    final by = rank(a).compareTo(rank(b));
    return by != 0 ? by : a.name.toLowerCase().compareTo(b.name.toLowerCase());
  });
  final names = subjectNames(svc);
  final mine = svc.myGradesByExam;

  return WidgetSnapshotInput(
    now: now,
    locale: locale,
    strings: widgetStrings(t),
    accentDark: accent.colors(Brightness.dark).ink,
    accentLight: accent.colors(Brightness.light).ink,
    studentName: svc.meName,
    school: active?.fullName ?? active?.name ?? me.schoolName,
    absences: Backbone.current.can(BackboneCapability.absences),
    documents: Backbone.current.can(BackboneCapability.documents),
    agenda: svc.agenda,
    upcoming: comingUp(svc.agenda, now, limit: kWidgetUpcomingLimit),
    average: group == null ? null : headlineAverage(group, semester).value,
    trend: semester == null ? const [] : averageTrend(semester),
    subjects: subjects,
    newest: [
      for (final e in latestGradedExams(svc, limit: kWidgetNewestGrades))
        WidgetGrade(title: e.name, subject: names[e.classId] == null ? '' : subjectLabel(names[e.classId]!), score: (mine[e.id]?.score ?? 0).toDouble(), date: examDay(e)),
    ],
  );
}

/// Keeps the home screen widgets current: saves a snapshot of what the app holds whenever the school data, the active school, the
/// theme or the language change (debounced), and an empty one on sign-out. The widgets work out what "now" is from the snapshot.
class WidgetService with WidgetsBindingObserver {
  WidgetService._();
  static final WidgetService instance = WidgetService._();

  /// How long changes are collected before one snapshot is written.
  Duration debounce = const Duration(milliseconds: 800);

  Timer? _timer;
  String? _last;
  bool _started = false;

  /// Test hook: where a finished snapshot goes. Defaults to the home_widget storage plus a reload of every widget.
  @visibleForTesting
  Future<void> Function(String json)? sink;

  bool get _supported => !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  Future<void> start() async {
    if (_started || !_supported) return;
    _started = true;
    try {
      await HomeWidget.setAppGroupId(kWidgetAppGroup);
    } catch (e) {
      debugPrint('Widgets: app group not set ($e)');
    }
    SchoolDataService.instance.addListener(_changed);
    ActiveAccountService.instance.addListener(_changed);
    ThemeService.instance.addListener(_changed);
    WidgetsBinding.instance.addObserver(this);
    _changed();
  }

  @override
  void didChangeLocales(List<Locale>? locales) => _changed();

  void _changed() {
    _timer?.cancel();
    _timer = Timer(debounce, () => unawaited(refresh()));
  }

  /// Writes the snapshot now. While the first load of a school is still running nothing is written, so the widgets keep what they show.
  Future<void> refresh() async {
    final svc = SchoolDataService.instance;
    if (svc.loading && svc.me == null) return;
    // The schools say whose grading rules apply, so a snapshot made before they are known would lose the average: the last one stays.
    if (svc.me != null && ActiveAccountService.instance.schools.isEmpty) return;
    final now = DateTime.now();
    final locale = PlatformDispatcher.instance.locale.languageCode == 'de' ? 'de' : 'en';
    final t = deviceStrings();
    final input = collectWidgetInput(svc, now, t, locale);
    final accent = ThemeService.instance.accent;
    final map = input == null
        ? buildSignedOutSnapshot(now: now, locale: locale, strings: widgetStrings(t), accentDark: accent.colors(Brightness.dark).ink, accentLight: accent.colors(Brightness.light).ink)
        : buildWidgetSnapshot(input);
    await _write(map);
  }

  /// Sign-out and mode switch: the widgets go to "Open Schuly" at once.
  Future<void> clear() async {
    _timer?.cancel();
    final t = deviceStrings();
    final accent = ThemeService.instance.accent;
    final locale = PlatformDispatcher.instance.locale.languageCode == 'de' ? 'de' : 'en';
    await _write(buildSignedOutSnapshot(now: DateTime.now(), locale: locale, strings: widgetStrings(t), accentDark: accent.colors(Brightness.dark).ink, accentLight: accent.colors(Brightness.light).ink), force: true);
  }

  Future<void> _write(Map<String, Object?> map, {bool force = false}) async {
    // The generation time alone is no reason to rewrite and redraw everything.
    final stable = jsonEncode({...map, 'generated': 0});
    if (!force && stable == _last) return;
    _last = stable;
    final json = jsonEncode(map);
    try {
      final out = sink;
      if (out != null) return await out(json);
      if (!_supported) return;
      await HomeWidget.saveWidgetData<String>(kWidgetSnapshotKey, json);
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        for (final kind in kIosWidgetKinds) {
          await HomeWidget.updateWidget(iOSName: kind);
        }
      } else {
        for (final name in kAndroidWidgetReceivers) {
          await HomeWidget.updateWidget(qualifiedAndroidName: name);
        }
      }
    } catch (e) {
      debugPrint('Widgets: snapshot not saved ($e)');
    }
  }
}
