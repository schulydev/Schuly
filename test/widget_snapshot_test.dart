import 'dart:convert';
import 'dart:ui' show Color;

import 'package:flutter_test/flutter_test.dart';
import 'package:schuly/domain/grade_report.dart';
import 'package:schuly/services/widgets/widget_links.dart';
import 'package:schuly/services/widgets/widget_snapshot.dart';
import 'package:schuly_api/schuly_api.dart';

AgendaEntryDto _entry(String id, AgendaEntryType type, DateTime start, DateTime? end, {String title = 'Maths', String? description, String? place}) => AgendaEntryDto((b) => b
  ..id = id
  ..entryType = type
  ..title = title
  ..description = description
  ..place = place
  ..date = start.toUtc()
  ..endDate = end?.toUtc());

WidgetSnapshotInput _input({List<AgendaEntryDto> agenda = const [], List<SubjectResult> subjects = const []}) => WidgetSnapshotInput(
      now: DateTime(2026, 11, 6, 10, 30),
      locale: 'de',
      strings: const {'now': 'Jetzt'},
      accentDark: const Color(0xFF4EA8FF),
      accentLight: const Color(0xFF0A6FD0),
      studentName: 'Mia Muster',
      school: 'BFS',
      agenda: agenda,
      subjects: subjects,
      average: 4.8333,
      trend: const [4.5, 4.8333],
    );

void main() {
  test('the snapshot is versioned, carries the accent and rounds numbers', () {
    final map = jsonDecode(jsonEncode(buildWidgetSnapshot(_input()))) as Map<String, dynamic>;
    expect(map['v'], kWidgetSnapshotVersion);
    expect(map['state'], 'ready');
    expect(map['accent'], {'dark': '#4EA8FF', 'light': '#0A6FD0'});
    expect(map['grades']['average'], 4.83);
    expect(map['strings']['now'], 'Jetzt');
  });

  test('the agenda keeps this week and six more ahead, in epoch milliseconds, with the teacher code stripped', () {
    final now = DateTime(2026, 11, 6, 10, 30);
    final map = widgetAgenda([
      _entry('old', AgendaEntryType.lesson, DateTime(2026, 10, 30, 8), DateTime(2026, 10, 30, 9)),
      _entry('monday', AgendaEntryType.lesson, DateTime(2026, 11, 2, 8), DateTime(2026, 11, 2, 9)),
      _entry('yesterday', AgendaEntryType.lesson, DateTime(2026, 11, 5, 8), DateTime(2026, 11, 5, 9)),
      _entry('today', AgendaEntryType.lesson, DateTime(2026, 11, 6, 8, 15), DateTime(2026, 11, 6, 9), description: 'Keller Thomas (KeTh)', place: ' B204 '),
      _entry('far', AgendaEntryType.test, DateTime(2026, 12, 20, 8), null),
      _entry('holiday', AgendaEntryType.holiday, DateTime(2026, 11, 2), DateTime(2026, 11, 6, 23, 59)),
    ], now);
    expect([for (final e in map) e['id']], ['holiday', 'monday', 'yesterday', 'today']);
    final today = map.last;
    expect(today['type'], 'lesson');
    expect(today['teacher'], 'Keller Thomas');
    expect(today['place'], 'B204');
    expect(today['start'], DateTime(2026, 11, 6, 8, 15).toUtc().millisecondsSinceEpoch);
  });

  test('a test inside a lesson becomes that lesson as a test, named only when its name says more', () {
    final now = DateTime(2026, 11, 6, 10, 30);
    final map = widgetAgenda([
      _entry('maths', AgendaEntryType.lesson, DateTime(2026, 11, 6, 8, 15), DateTime(2026, 11, 6, 9), title: 'Mathematik'),
      _entry('t1', AgendaEntryType.test, DateTime(2026, 11, 6, 8, 15), DateTime(2026, 11, 6, 9), title: 'Mathematik Prüfung Funktionen'),
      _entry('eng', AgendaEntryType.lesson, DateTime(2026, 11, 6, 10, 10), DateTime(2026, 11, 6, 11, 45), title: 'Englisch'),
      _entry('t2', AgendaEntryType.test, DateTime(2026, 11, 6, 10, 10), DateTime(2026, 11, 6, 11, 45), title: 'Vocabulary Unit 5'),
      _entry('alone', AgendaEntryType.test, DateTime(2026, 11, 6, 13), DateTime(2026, 11, 6, 14), title: 'Test Mietrecht'),
    ], now);
    expect([for (final e in map) e['id']], ['maths', 'eng', 'alone']);
    expect([for (final e in map) e['type']], ['test', 'test', 'test']);
    expect([for (final e in map) e['title']], ['Mathematik', 'Englisch', 'Test Mietrecht']);
    expect([for (final e in map) e['testName']], [null, 'Vocabulary Unit 5', null]);
  });

  test('only graded dots are listed', () {
    final exam = ExamDto((b) => b
      ..id = 'e'
      ..name = 'T'
      ..classAverage = 4);
    ExamGrade row(double s, double w) => ExamGrade(exam: exam, subject: 'M', date: null, score: s, weighting: w, schoolId: null);
    final subject = SubjectResult(key: 'm', name: 'Maths', grade: 5, marker: null, counted: true, rows: [row(5.5, 1), row(0, 1)])..exact = 5.25;
    final map = buildWidgetSnapshot(_input(subjects: [subject]));
    final subjects = (map['grades'] as Map)['subjects'] as List;
    expect(subjects.single['dots'], [
      {'s': 5.5, 'w': 1.0},
    ]);
  });

  test('the signed out snapshot holds no data', () {
    final map = buildSignedOutSnapshot(now: DateTime(2026, 11, 6), locale: 'en', strings: const {}, accentDark: const Color(0xFF4EA8FF), accentLight: const Color(0xFF0A6FD0));
    expect(map['state'], 'signedOut');
    expect(map['agenda'], isEmpty);
    expect(map['student'], isNull);
  });

  group('widget links', () {
    final now = DateTime(2026, 11, 6);
    test('parses targets and a day', () {
      expect(WidgetLink.parse(Uri.parse('schulywidget://open/studentId'), now)?.target, WidgetTarget.studentId);
      final lesson = WidgetLink.parse(Uri.parse('schulywidget://open/timetable?day=2026-11-09'), now)!;
      expect(lesson.target, WidgetTarget.timetable);
      expect(lesson.day, DateTime(2026, 11, 9));
    });

    test('ignores other schemes and unknown targets', () {
      expect(WidgetLink.parse(Uri.parse('https://open/home'), now), isNull);
      expect(WidgetLink.parse(Uri.parse('schulywidget://open/nothing'), now), isNull);
    });

    test('an old link is dropped when it is finally taken', () {
      final links = WidgetLinks.instance;
      links.pending.value = WidgetLink(WidgetTarget.home, at: DateTime.now().subtract(const Duration(minutes: 5)));
      expect(links.take(), isNull);
      links.pending.value = WidgetLink(WidgetTarget.home, at: DateTime.now());
      expect(links.take()?.target, WidgetTarget.home);
      expect(links.pending.value, isNull);
    });
  });
}
