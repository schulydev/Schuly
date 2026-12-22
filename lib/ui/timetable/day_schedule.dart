import 'package:schuly_api/schuly_api.dart';

const Duration kFallbackLessonDuration = Duration(minutes: 45);
const int kMinBreakMinutes = 5;
const int kMaxBreakMinutes = 120;
const int kMinLunchBreakMinutes = 30;

sealed class DayItem {
  DateTime get start;
  DateTime get end;

  bool isCurrentAt(DateTime now) => !now.isBefore(start) && now.isBefore(end);

  Duration remainingAt(DateTime now) => end.difference(now);
}

final class LessonItem extends DayItem {
  LessonItem(this.entry, {this.test});

  final AgendaEntryDto entry;

  /// The test written in this lesson, when the school lists it as an entry of its own.
  final AgendaEntryDto? test;

  bool get isTest => test != null || entry.entryType == AgendaEntryType.test;

  /// What the test is called, unless that says no more than the lesson's own title ("Prüfung Mathematik").
  String? get testName {
    final name = test?.title.trim() ?? '';
    return name.isEmpty || name.toLowerCase().contains(entry.title.trim().toLowerCase()) ? null : name;
  }

  @override
  DateTime get start => entry.date.toLocal();

  bool get hasEndTime => entry.endDate != null;

  @override
  // Entries without a server-provided end time still need a layout end point;
  // 45 minutes is a reasonable default lesson length, not a real schedule fact.
  DateTime get end => hasEndTime ? entry.endDate!.toLocal() : start.add(kFallbackLessonDuration);
}

final class BreakItem extends DayItem {
  BreakItem({required this.start, required this.end});

  @override
  final DateTime start;

  @override
  final DateTime end;

  int get minutes => end.difference(start).inMinutes;

  bool get isLunch {
    if (minutes < kMinLunchBreakMinutes) return false;
    const windowStart = 11 * 60;
    const windowEnd = 13 * 60 + 30;
    final startMinuteOfDay = start.hour * 60 + start.minute;
    final endMinuteOfDay = end.hour * 60 + end.minute;
    return startMinuteOfDay >= windowStart && endMinuteOfDay <= windowEnd;
  }
}

/// The entries as lessons in order, with every test folded into the lesson it overlaps, as the web does. A test without
/// a lesson around it stays an entry of its own.
List<LessonItem> foldTests(Iterable<AgendaEntryDto> entries) {
  bool overlap(LessonItem a, LessonItem b) => a.start.isBefore(b.end) && b.start.isBefore(a.end);
  final all = [for (final e in entries) LessonItem(e)]..sort((a, b) => a.start.compareTo(b.start));
  final tests = [for (final i in all) if (i.entry.entryType == AgendaEntryType.test) i];
  final folded = <LessonItem>{};
  final out = <LessonItem>[];
  for (final item in all) {
    if (item.entry.entryType != AgendaEntryType.lesson) continue;
    final test = tests.where((t) => overlap(t, item)).firstOrNull;
    if (test != null) folded.add(test);
    out.add(LessonItem(item.entry, test: test?.entry));
  }
  return [...out, for (final i in all) if (i.entry.entryType != AgendaEntryType.lesson && !folded.contains(i)) i]..sort((a, b) => a.start.compareTo(b.start));
}

List<DayItem> buildDaySchedule(List<AgendaEntryDto> entries, {bool withBreaks = true}) {
  final items = <DayItem>[];
  DateTime? previousEnd;
  for (final lesson in foldTests(entries)) {
    if (withBreaks && previousEnd != null) {
      final gapMinutes = lesson.start.difference(previousEnd).inMinutes;
      if (gapMinutes >= kMinBreakMinutes && gapMinutes <= kMaxBreakMinutes) {
        items.add(BreakItem(start: previousEnd, end: lesson.start));
      }
    }
    items.add(lesson);
    previousEnd = lesson.end;
  }
  return items;
}

DayItem? currentItem(List<DayItem> items, DateTime now) {
  for (final item in items) {
    if (item.isCurrentAt(now)) return item;
  }
  return null;
}

final RegExp _shortCodeSuffix = RegExp(r'\s*\([A-Za-z]{2,6}\)\s*$');

// The API's description field appends a trailing teacher short code, e.g.
// "Bachofner Manuel (BaMa)". Strip it for display; leave anything else as is.
String stripShortCode(String s) => s.replaceFirst(_shortCodeSuffix, '');
