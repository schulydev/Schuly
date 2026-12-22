import 'dart:ui' show Color;

import 'package:schuly_api/schuly_api.dart';

import '../../domain/grade_math.dart';
import '../../domain/grade_report.dart';
import '../../ui/timetable/day_schedule.dart';

/// The version of the snapshot the home screen widgets read. Both native sides ignore a version they do not know and show
/// "Open Schuly", so a change that old widgets cannot read has to raise it.
const int kWidgetSnapshotVersion = 1;

/// How far the agenda reaches into the future; the widgets work from it without the app running.
/// Past it they ask to open Schuly instead of claiming there is nothing; both native sides know this number.
const int kWidgetAgendaDaysAhead = 42;

/// How many upcoming entries are saved: more than a widget shows, as the first ones pass while the app stays closed.
const int kWidgetUpcomingLimit = 40;

/// How many new grades the grade widget can show.
const int kWidgetNewestGrades = 8;

/// A graded exam the grade widget lists.
class WidgetGrade {
  const WidgetGrade({required this.title, required this.subject, required this.score, required this.date});

  final String title;
  final String subject;
  final double score;
  final DateTime? date;
}

/// Everything the snapshot is made of, already worked out by the app's own functions, so the builder only lays it out.
class WidgetSnapshotInput {
  const WidgetSnapshotInput({
    required this.now,
    required this.locale,
    required this.strings,
    required this.accentDark,
    required this.accentLight,
    this.studentName,
    this.school,
    this.studentId = true,
    this.absences = true,
    this.documents = false,
    this.agenda = const [],
    this.upcoming = const [],
    this.gradeLabel,
    this.average,
    this.trend = const [],
    this.subjects = const [],
    this.newest = const [],
  });

  final DateTime now;

  /// "de" or "en".
  final String locale;
  final Map<String, String> strings;
  final Color accentDark;
  final Color accentLight;
  final String? studentName;
  final String? school;
  final bool studentId;
  final bool absences;
  final bool documents;
  final List<AgendaEntryDto> agenda;
  final List<AgendaEntryDto> upcoming;
  final String? gradeLabel;
  final double? average;
  final List<double> trend;
  final List<SubjectResult> subjects;
  final List<WidgetGrade> newest;
}

String _hex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

int _ms(DateTime d) => d.toUtc().millisecondsSinceEpoch;

String _type(AgendaEntryType t) => switch (t) {
      AgendaEntryType.test => 'test',
      AgendaEntryType.event => 'event',
      AgendaEntryType.holiday => 'holiday',
      _ => 'lesson',
    };

double _round(double v) => (v * 100).round() / 100;

/// The entries a widget can need: from Monday of this week (the week widget shows all of it) and at least yesterday to [kWidgetAgendaDaysAhead] days ahead, as plain maps with epoch milliseconds.
/// A test that overlaps a lesson is part of that lesson, as in the app: it is one "test" entry with the lesson's title and times, and
/// [testName] holds the test's own name when that says more than the lesson's.
List<Map<String, Object?>> widgetAgenda(Iterable<AgendaEntryDto> agenda, DateTime now) {
  final from = DateTime(now.year, now.month, now.day - (now.weekday > 1 ? now.weekday - 1 : 1));
  final to = DateTime(now.year, now.month, now.day + kWidgetAgendaDaysAhead + 1);
  final window = [
    for (final a in agenda)
      // Holidays from further ahead too: they say why there are no lessons once the saved days have run out.
      if ((a.entryType == AgendaEntryType.holiday || a.date.toLocal().isBefore(to)) && (a.endDate ?? a.date).toLocal().isAfter(from)) a,
  ];
  Map<String, Object?> entry(AgendaEntryDto a, {String? type, String? title, String? testName}) => {
        'id': a.id ?? '${a.entryType.name}-${_ms(a.date)}',
        'type': type ?? _type(a.entryType),
        'title': title ?? a.title,
        'testName': testName,
        'place': (a.place?.trim().isEmpty ?? true) ? null : a.place!.trim(),
        'teacher': a.entryType == AgendaEntryType.lesson && (a.description?.trim().isNotEmpty ?? false) ? stripShortCode(a.description!.trim()) : null,
        'start': _ms(a.date),
        'end': a.endDate == null ? null : _ms(a.endDate!),
      };
  final out = <Map<String, Object?>>[
    for (final item in foldTests(window.where((a) => a.entryType != AgendaEntryType.holiday)))
      entry(item.entry, type: item.isTest ? 'test' : null, testName: item.test == null ? null : item.testName),
    for (final a in window)
      if (a.entryType == AgendaEntryType.holiday) entry(a),
  ];
  return out..sort((a, b) => (a['start'] as int).compareTo(b['start'] as int));
}

/// The snapshot the widgets read, as the map that is saved as JSON. Pure: [WidgetSnapshotInput.now] is the only clock.
Map<String, Object?> buildWidgetSnapshot(WidgetSnapshotInput i) {
  final today = DateTime(i.now.year, i.now.month, i.now.day);
  final subjects = [
    for (final s in i.subjects)
      if (s.grade != null || s.rows.any((r) => isGradedScore(r.score)))
        {
          'name': s.name,
          'grade': s.grade == null ? null : _round(s.grade!),
          'exact': s.exact == null ? null : _round(s.exact!),
          'counted': s.counted,
          'dots': [
            for (final r in s.rows)
              if (isGradedScore(r.score)) {'s': r.score, 'w': r.weighting},
          ],
        },
  ];
  return {
    'v': kWidgetSnapshotVersion,
    'state': 'ready',
    'generated': _ms(i.now),
    'locale': i.locale,
    'accent': {'dark': _hex(i.accentDark), 'light': _hex(i.accentLight)},
    'student': i.studentName == null && i.school == null ? null : {'name': i.studentName ?? '', 'school': i.school ?? ''},
    'caps': {'studentId': i.studentId, 'absences': i.absences, 'documents': i.documents},
    'agenda': widgetAgenda(i.agenda, i.now),
    'grades': {
      'label': i.gradeLabel,
      'average': i.average == null ? null : _round(i.average!),
      'trend': [for (final v in i.trend) _round(v)],
      'subjects': subjects,
      'newest': [
        for (final g in i.newest.take(kWidgetNewestGrades)) {'title': g.title, 'subject': g.subject, 'score': g.score, 'date': g.date == null ? null : _ms(g.date!)},
      ],
    },
    'upcoming': [
      for (final a in i.upcoming.take(kWidgetUpcomingLimit))
        {'type': _type(a.entryType), 'title': a.title, 'place': (a.place?.trim().isEmpty ?? true) ? null : a.place!.trim(), 'start': _ms(a.date), 'end': a.endDate == null ? null : _ms(a.endDate!)},
    ],
    'today': _ms(today),
    'strings': i.strings,
  };
}

/// What the widgets show when nobody is signed in: "Open Schuly". Carries the texts and the accent so it still looks right.
Map<String, Object?> buildSignedOutSnapshot({required DateTime now, required String locale, required Map<String, String> strings, required Color accentDark, required Color accentLight}) => {
      'v': kWidgetSnapshotVersion,
      'state': 'signedOut',
      'generated': _ms(now),
      'locale': locale,
      'accent': {'dark': _hex(accentDark), 'light': _hex(accentLight)},
      'student': null,
      'caps': {'studentId': false, 'absences': false, 'documents': false},
      'agenda': const <Object?>[],
      'grades': {'label': null, 'average': null, 'trend': const <Object?>[], 'subjects': const <Object?>[], 'newest': const <Object?>[]},
      'upcoming': const <Object?>[],
      'strings': strings,
    };
