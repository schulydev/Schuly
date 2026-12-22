import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';
import 'package:schuly_api/schuly_api.dart';

import '../../l10n/app_localizations.dart';
import '../../services/outlook_calendar.dart';
import '../core/dates.dart';
import '../core/theme/schuly_theme.dart';
import '../core/ui/sheet.dart';
import 'day_schedule.dart';
import 'outlook_events.dart';

/// The week under the day strip, always whole: the hours share the height there is, so nothing scrolls. All-day entries
/// are bars across their days on top. Lessons are plain, tests red, events and Outlook entries in their colour.
class WeekGlance extends StatelessWidget {
  const WeekGlance({super.key, required this.days, required this.agenda, required this.now, this.outlook = const []});

  final List<DateTime> days;

  /// Everything, not only this week's: the hours shown come from all lessons, so they stay the same from week to week.
  final List<AgendaEntryDto> agenda;
  final DateTime now;

  /// The linked accounts' calendar events this week, in their account's colour, as the web merges them.
  final List<OutlookEvent> outlook;

  static const double hoursWidth = 30;
  static const double _barHeight = 20;
  static const int _maxBars = 3;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final colors = context.theme.colors;
    final tokens = context.tokens;
    final typography = context.theme.typography;
    final today = DateTime(now.year, now.month, now.day);

    final blocks = [
      for (final d in days)
        [
          for (final l in foldTests([for (final a in agenda) if (!isAllDayEntry(a) && sameDay(dayOf(a.date), d)) a])) _Block.lesson(context, l),
          for (final e in outlook) if (!e.allDay && sameDay(e.start, d)) _Block(e.start, sameDay(e.start, e.end) ? e.end : DateTime(d.year, d.month, d.day, 23, 59), e.title, e.location, outlookColor(e), () => showOutlookEvent(context, e)),
        ],
    ];
    final (from, to) = weekHours(agenda, [for (final day in blocks) for (final b in day) (b.start, b.end)]);

    final bars = <_Bar>[
      for (final a in agenda)
        if (isAllDayEntry(a)) ?_Bar.over(days, dayOf(a.date), dayOf(a.endDate ?? a.date), a.title, a.entryType == AgendaEntryType.holiday ? tokens.calendarHoliday : tokens.calendarEvent, () => _showEntry(context, LessonItem(a))),
      for (final e in outlook)
        if (e.allDay) ?_Bar.over(days, e.start, e.lastDay, e.title, outlookColor(e), () => showOutlookEvent(context, e)),
    ]..sort((a, b) => a.first != b.first ? a.first - b.first : b.last - a.last);
    final rows = <List<_Bar>>[];
    for (final bar in bars) {
      final row = rows.where((r) => r.every((o) => o.last < bar.first || o.first > bar.last)).firstOrNull;
      row == null ? rows.add([bar]) : row.add(bar);
    }

    return LayoutBuilder(
      builder: (context, box) {
        final column = (box.maxWidth - hoursWidth) / days.length;
        final shown = rows.length > _maxBars ? _maxBars - 1 : rows.length;
        final barRows = math.min(rows.length, _maxBars);
        final top = barRows * (_barHeight + 3) + (barRows > 0 ? 8.0 : 6.0);
        final hour = (box.maxHeight - top) / (to - from);
        double y(DateTime d) => top + (d.hour + d.minute / 60 - from) * hour;
        // Every hour gets its line; the numbers thin out before they get crowded.
        final step = hour < 22 ? 2 : 1;
        return Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            for (final (i, d) in days.indexed)
              if (sameDay(d, today))
                Positioned(
                  left: hoursWidth + i * column,
                  width: column,
                  top: top,
                  bottom: 0,
                  child: DecoratedBox(decoration: BoxDecoration(color: colors.foreground.withValues(alpha: 0.035), borderRadius: BorderRadius.circular(SchulyRadii.md))),
                ),
            for (var h = from; h < to; h++) ...[
              Positioned(top: top + (h - from) * hour, left: hoursWidth, right: 0, child: Container(height: 1, color: colors.border)),
              if ((h - from) % step == 0)
                Positioned(
                  top: top + (h - from) * hour - 7,
                  left: 0,
                  width: hoursWidth - 8,
                  child: Text('$h', textAlign: TextAlign.right, style: typography.body.xs3.copyWith(fontSize: 11, height: 1.25, color: colors.mutedForeground)),
                ),
            ],
            for (final (r, row) in rows.take(shown).indexed)
              for (final bar in row)
                Positioned(
                  top: r * (_barHeight + 3),
                  left: hoursWidth + bar.first * column + 1.5,
                  width: (bar.last - bar.first + 1) * column - 3,
                  height: _barHeight,
                  child: _BarView(bar: bar),
                ),
            if (rows.length > shown)
              for (var i = 0; i < days.length; i++)
                if (rows.skip(shown).expand((r) => r).where((b) => b.first <= i && b.last >= i).toList() case final hidden when hidden.isNotEmpty)
                  Positioned(
                    top: shown * (_barHeight + 3),
                    left: hoursWidth + i * column,
                    width: column,
                    height: _barHeight,
                    child: FTappable(
                      onPress: () => _showBars(context, t, days[i], [for (final b in bars) if (b.first <= i && b.last >= i) b]),
                      child: Center(child: Text('+${hidden.length}', style: typography.body.xs3.copyWith(fontSize: 11, color: colors.mutedForeground))),
                    ),
                  ),
            for (final (i, day) in blocks.indexed)
              for (final p in _lanes(day))
                Positioned(
                  top: y(p.block.start) + 1,
                  height: math.max(y(p.block.end) - y(p.block.start) - 2, 14),
                  left: hoursWidth + i * column + 1.5 + p.lane * (column - 3) / p.lanes,
                  width: (column - 3) / p.lanes - (p.lanes > 1 ? 1 : 0),
                  child: _BlockView(block: p.block, done: !p.block.end.isAfter(now) && sameDay(days[i], today)),
                ),
            for (final (i, d) in days.indexed)
              if (sameDay(d, today) && now.hour >= from && now.hour < to)
                Positioned(
                  top: y(now) - 4,
                  left: hoursWidth + i * column - 2,
                  width: column + 2,
                  height: 8,
                  child: IgnorePointer(
                    child: Row(children: [
                      Container(width: 8, height: 8, decoration: BoxDecoration(color: tokens.ink, shape: BoxShape.circle)),
                      Expanded(child: Container(height: 1.5, color: tokens.ink)),
                    ]),
                  ),
                ),
          ],
        );
      },
    );
  }

  static Future<void> _showEntry(BuildContext context, LessonItem item) {
    final dates = Dates(context);
    final entry = item.entry;
    final start = entry.date.toLocal(), end = entry.endDate?.toLocal();
    final several = end != null && !sameDay(dayOf(start), dayOf(end));
    final when = isAllDayEntry(entry)
        ? (several ? '${dates.dayLong(start)} - ${dates.dayLong(end)}' : dates.dayLong(start))
        : '${dates.dayLong(start)}, ${end == null ? dates.hm(start) : '${dates.hm(start)} - ${dates.hm(end)}'}';
    final lines = [?item.test?.title, entry.place, if (entry.description != null) stripShortCode(entry.description!)].whereType<String>().where((l) => l.trim().isNotEmpty);
    return showSchulySheet<void>(
      context,
      builder: (ctx) => SchulySheet(
        title: entry.title,
        subtitle: when,
        body: lines.isEmpty ? null : Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [for (final l in lines) Text(l, style: ctx.theme.typography.body.md)]),
      ),
    );
  }

  static Future<void> _showBars(BuildContext context, AppLocalizations t, DateTime day, List<_Bar> bars) => showSchulySheet<void>(
        context,
        builder: (_) => SchulySheet(
          title: Dates(context).dayLong(day),
          subtitle: t.timetableAllDayCount(bars.length),
          body: FTileGroup(divider: FItemDivider.full, children: [for (final b in bars) FTile(title: Text(b.title), onPress: b.onTap)]),
        ),
      );
}

bool isAllDayEntry(AgendaEntryDto a) => a.entryType == AgendaEntryType.holiday || (a.endDate != null && a.endDate!.difference(a.date).inHours >= 20);

/// The hours the week view shows: from the earliest to the latest lesson of the whole timetable, wider only in a week
/// with something outside of them.
(int, int) weekHours(Iterable<AgendaEntryDto> agenda, Iterable<(DateTime, DateTime)> thisWeek) {
  var from = 24, to = 0;
  void fit(DateTime start, DateTime end) {
    from = math.min(from, start.hour);
    to = math.max(to, sameDay(start, end) ? end.hour + (end.minute > 0 ? 1 : 0) : 24);
  }

  for (final a in agenda) {
    if (a.entryType != AgendaEntryType.lesson && a.entryType != AgendaEntryType.test || isAllDayEntry(a)) continue;
    final item = LessonItem(a);
    fit(item.start, item.end);
  }
  for (final (start, end) in thisWeek) {
    fit(start, end);
  }
  return to <= from ? (8, 17) : (from, to);
}

/// An all-day entry over the days from [first] to [last] of the week.
class _Bar {
  const _Bar(this.first, this.last, this.title, this.color, this.onTap);

  static _Bar? over(List<DateTime> days, DateTime from, DateTime until, String title, Color color, VoidCallback onTap) {
    final first = days.indexWhere((d) => !d.isBefore(dayOf(from)));
    final last = days.lastIndexWhere((d) => !d.isAfter(dayOf(until)));
    return first < 0 || last < first ? null : _Bar(first, last, title, color, onTap);
  }

  final int first;
  final int last;
  final String title;
  final Color color;
  final VoidCallback onTap;
}

class _BarView extends StatelessWidget {
  const _BarView({required this.bar});

  final _Bar bar;

  @override
  Widget build(BuildContext context) => FTappable(
        onPress: bar.onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7),
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(color: context.theme.colors.muted, borderRadius: BorderRadius.circular(6)),
          child: Row(
            spacing: 5,
            children: [
              Container(width: 6, height: 6, decoration: BoxDecoration(color: bar.color, shape: BoxShape.circle)),
              Expanded(child: Text(bar.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.theme.typography.body.xs3.copyWith(fontSize: 11, height: 1.2, fontWeight: FontWeight.w500))),
            ],
          ),
        ),
      );
}

/// A timed block in a day column. [color] is null for an ordinary lesson.
class _Block {
  const _Block(this.start, this.end, this.title, this.place, this.color, this.onTap);

  factory _Block.lesson(BuildContext context, LessonItem l) {
    final tokens = context.tokens;
    final color = l.isTest ? tokens.calendarTest : (l.entry.entryType == AgendaEntryType.event ? tokens.calendarEvent : null);
    return _Block(l.start, l.end, l.entry.title, l.entry.place, color, () => WeekGlance._showEntry(context, l));
  }

  final DateTime start;
  final DateTime end;
  final String title;
  final String? place;
  final Color? color;
  final VoidCallback onTap;
}

/// Entries that overlap share the column side by side.
List<({_Block block, int lane, int lanes})> _lanes(List<_Block> blocks) {
  final out = <({_Block block, int lane, int lanes})>[];
  var cluster = <(_Block, int)>[];
  var ends = <DateTime>[];
  void close() {
    out.addAll([for (final (b, lane) in cluster) (block: b, lane: lane, lanes: ends.length)]);
    cluster = [];
    ends = [];
  }

  for (final b in [...blocks]..sort((a, b) => a.start.compareTo(b.start))) {
    if (ends.every((e) => !b.start.isBefore(e))) close();
    var lane = ends.indexWhere((e) => !b.start.isBefore(e));
    if (lane < 0) {
      lane = ends.length;
      ends.add(b.end);
    } else {
      ends[lane] = b.end;
    }
    cluster.add((b, lane));
  }
  close();
  return out;
}

/// The title over as many lines as the block has, whole words only, and the room below when there is a line left for it.
class _BlockView extends StatelessWidget {
  const _BlockView({required this.block, required this.done});

  final _Block block;
  final bool done;

  static const double _line = 13;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final color = block.color;
    final style = context.theme.typography.body.xs3.copyWith(fontSize: 10.5, height: _line / 10.5, letterSpacing: -0.15, fontWeight: FontWeight.w500);
    final place = block.place?.trim() ?? '';
    return FTappable(
      onPress: block.onTap,
      child: Opacity(
        opacity: done ? 0.5 : 1,
        child: Container(
          padding: const EdgeInsets.fromLTRB(5, 3, 3, 2),
          decoration: BoxDecoration(color: color == null ? colors.muted : Color.alphaBlend(color.withValues(alpha: 0.22), context.tokens.card), borderRadius: BorderRadius.circular(7)),
          child: LayoutBuilder(builder: (context, box) {
            final lines = math.max(1, (box.maxHeight / _line).floor());
            final scaler = MediaQuery.textScalerOf(context);
            final titleLines = math.max(1, lines - (place.isEmpty || lines < 2 ? 0 : 1));
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(fitWords(block.title, style, box.maxWidth), maxLines: (titleLines / scaler.scale(1)).floor().clamp(1, 4), overflow: TextOverflow.ellipsis, style: style),
                if (place.isNotEmpty && lines > 1) Text(place, maxLines: 1, overflow: TextOverflow.ellipsis, style: style.copyWith(fontWeight: FontWeight.w400, color: colors.mutedForeground)),
              ],
            );
          }),
        ),
      ),
    );
  }
}

/// [text] with every word that is wider than [width] cut to fit, as Flutter would break it anywhere otherwise.
String fitWords(String text, TextStyle style, double width) {
  double measure(String s) {
    final painter = TextPainter(text: TextSpan(text: s, style: style), textDirection: TextDirection.ltr, maxLines: 1)..layout();
    final w = painter.width;
    painter.dispose();
    return w;
  }

  return text.trim().split(RegExp(r'\s+')).map((word) {
    if (measure(word) <= width) return word;
    var end = word.length - 1;
    while (end > 1 && measure('${word.substring(0, end)}…') > width) {
      end--;
    }
    return '${word.substring(0, end)}…';
  }).join(' ');
}
