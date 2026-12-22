import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';
import 'package:intl/intl.dart';

import '../../../l10n/app_localizations.dart';
import '../dates.dart';
import '../theme/schuly_theme.dart';
import 'motion.dart';

/// A month to pick a day from: the ISO weeks down the side, the chosen day's week marked, arrows and a swipe for the
/// next month, and the month and the year as dropdowns for the way further. As wide as the room it has, and always six
/// weeks tall, so nothing below it moves.
///
/// With [until] and [onRange] it shows the days from [value] to [until], and dragging over days chooses them in one go.
/// A drag then never turns the month, which the arrows and the dropdowns still do.
class MonthCalendar extends StatefulWidget {
  const MonthCalendar({super.key, required this.value, required this.first, required this.last, required this.onPick, this.marks, this.until, this.focus, this.onRange});

  final DateTime value;
  final DateTime first;
  final DateTime last;
  final ValueChanged<DateTime> onPick;

  /// The colour of the dot under a day, or null.
  final Color? Function(DateTime day)? marks;

  /// The last chosen day, when [value] is only the first of several.
  final DateTime? until;

  /// The day whose month is shown first; [value] when null.
  final DateTime? focus;

  /// The days a drag spans, earlier one first, on every change; [done] when the finger lifts.
  final void Function(DateTime from, DateTime until, {required bool done})? onRange;

  @override
  State<MonthCalendar> createState() => _MonthCalendarState();
}

enum _Menu { month, year }

/// The Mondays of the six weeks that show [month].
List<DateTime> weeksOfMonth(DateTime month) {
  final monday = mondayOf(DateTime(month.year, month.month));
  return [for (var w = 0; w < 6; w++) DateTime(monday.year, monday.month, monday.day + 7 * w)];
}

class _MonthCalendarState extends State<MonthCalendar> {
  static const double _bar = 40;
  static const double _names = 26;
  static const double _row = 38;
  static const double _weekWidth = 30;

  late final PageController _pages = PageController(initialPage: _index(widget.focus ?? widget.value));
  late int _page = _index(widget.focus ?? widget.value);
  _Menu? _menu;

  int _index(DateTime d) => (d.year - widget.first.year) * 12 + d.month - widget.first.month;
  DateTime _month(int index) => DateTime(widget.first.year, widget.first.month + index);
  int get _count => _index(widget.last) + 1;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  DateTime get _until => widget.until ?? widget.value;

  DateTime? _dragFrom;
  DateTime? _dragTo;

  /// The day under [position] in a grid [width] wide, kept inside the days that may be chosen.
  DateTime _dayAt(Offset position, double width) {
    final column = ((position.dx - _weekWidth) / ((width - _weekWidth) / 7)).floor().clamp(0, 6);
    final monday = weeksOfMonth(_month(_page))[(position.dy / _row).floor().clamp(0, 5)];
    final day = DateTime(monday.year, monday.month, monday.day + column);
    final first = dayOf(widget.first), last = dayOf(widget.last);
    return day.isBefore(first) ? first : (day.isAfter(last) ? last : day);
  }

  void _dragged(DateTime day) {
    if (_dragTo != null && sameDay(day, _dragTo!)) return;
    HapticFeedback.selectionClick();
    _dragTo = day;
    _report(done: false);
  }

  void _report({required bool done}) {
    final a = _dragFrom!, b = _dragTo!;
    a.isAfter(b) ? widget.onRange!(b, a, done: done) : widget.onRange!(a, b, done: done);
  }

  /// Dragging over the days, ahead of the sheet around them, which would scroll or close.
  Widget _draggable(Widget grid) => LayoutBuilder(
        builder: (context, box) => RawGestureDetector(
          gestures: {
            _DayDrag: GestureRecognizerFactoryWithHandlers<_DayDrag>(
              () => _DayDrag(debugOwner: this),
              (drag) => drag
                ..dragStartBehavior = DragStartBehavior.down
                ..onStart = (d) {
                  _dragTo = null;
                  _dragFrom = _dayAt(d.localPosition, box.maxWidth);
                  _dragged(_dragFrom!);
                }
                ..onUpdate = ((d) => _dragged(_dayAt(d.localPosition, box.maxWidth)))
                ..onEnd = (_) => _report(done: true),
            ),
          },
          child: grid,
        ),
      );

  void _step(int by) {
    setState(() => _menu = null);
    _pages.animateToPage((_page + by).clamp(0, _count - 1), duration: Motion.of(context, Motion.base) + const Duration(milliseconds: 1), curve: Motion.ease);
  }

  void _jump(int year, int month) {
    setState(() => _menu = null);
    _pages.jumpToPage(_index(DateTime(year, month)).clamp(0, _count - 1));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final t = AppLocalizations.of(context)!;
    final dates = Dates(context);
    final shown = _month(_page);
    final small = typography.body.xs2.copyWith(color: colors.mutedForeground);
    final monday = mondayOf(widget.value);

    Widget arrow(IconData icon, String label, int by) {
      final can = _page + by >= 0 && _page + by < _count;
      return FTappable(
        onPress: can ? () => _step(by) : null,
        semanticsLabel: label,
        behavior: HitTestBehavior.opaque,
        child: SizedBox.square(dimension: _bar, child: Icon(icon, size: 20, color: can ? colors.foreground : colors.mutedForeground.withValues(alpha: 0.4))),
      );
    }

    Widget dropdown(_Menu menu, String label) => FTappable(
          onPress: () => setState(() => _menu = _menu == menu ? null : menu),
          semanticsExpanded: _menu == menu,
          child: Container(
            height: 34,
            padding: const EdgeInsets.fromLTRB(12, 0, 8, 0),
            decoration: BoxDecoration(color: _menu == menu ? colors.muted : const Color(0x00000000), borderRadius: BorderRadius.circular(17)),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 4,
              children: [
                Text(label, style: typography.body.md.copyWith(fontWeight: FontWeight.w600)),
                Icon(FLucideIcons.chevronDown, size: 15, color: colors.mutedForeground),
              ],
            ),
          ),
        );

    return SizedBox(
      height: _bar + _names + 6 * _row,
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: _bar,
                child: Row(
                  children: [
                    arrow(FLucideIcons.chevronLeft, t.calendarPreviousMonth, -1),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          children: [
                            _anchor(_Menu.month, dropdown(_Menu.month, DateFormat.MMMM(dates.locale).format(shown))),
                            _anchor(_Menu.year, dropdown(_Menu.year, '${shown.year}')),
                          ],
                        ),
                      ),
                    ),
                    arrow(FLucideIcons.chevronRight, t.calendarNextMonth, 1),
                  ],
                ),
              ),
              SizedBox(
                height: _names,
                child: Row(
                  children: [
                    SizedBox(width: _weekWidth, child: Center(child: Text('#', style: small.copyWith(color: colors.mutedForeground.withValues(alpha: 0.6))))),
                    for (var d = 0; d < 7; d++) Expanded(child: Center(child: Text(dates.weekdayShort(DateTime(monday.year, monday.month, monday.day + d)), style: small))),
                  ],
                ),
              ),
              Expanded(
                child: (widget.onRange == null ? (Widget grid) => grid : _draggable)(PageView.builder(
                  controller: _pages,
                  physics: widget.onRange == null ? null : const NeverScrollableScrollPhysics(),
                  itemCount: _count,
                  onPageChanged: (p) => setState(() => _page = p),
                  itemBuilder: (context, i) => Column(children: [for (final week in weeksOfMonth(_month(i))) _week(context, week, _month(i))]),
                )),
              ),
            ],
          ),
          if (_menu != null) ...[
            Positioned.fill(child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => setState(() => _menu = null))),
            CompositedTransformFollower(
              link: _links[_menu!]!,
              targetAnchor: Alignment.bottomCenter,
              followerAnchor: Alignment.topCenter,
              offset: const Offset(0, 4),
              child: _menu == _Menu.month
                  ? _MenuCard(
                      key: const ValueKey(_Menu.month),
                      width: 148,
                      labels: [for (var m = 1; m <= 12; m++) DateFormat.MMMM(dates.locale).format(DateTime(2026, m))],
                      selected: shown.month - 1,
                      onPick: (i) => _jump(shown.year, i + 1),
                    )
                  : _MenuCard(
                      key: const ValueKey(_Menu.year),
                      width: 104,
                      labels: [for (var y = widget.first.year; y <= widget.last.year; y++) '$y'],
                      selected: shown.year - widget.first.year,
                      onPick: (i) => _jump(widget.first.year + i, shown.month),
                    ),
            ),
          ],
        ],
      ),
    );
  }

  final Map<_Menu, LayerLink> _links = {for (final m in _Menu.values) m: LayerLink()};
  Widget _anchor(_Menu menu, Widget child) => CompositedTransformTarget(link: _links[menu]!, child: child);

  Widget _week(BuildContext context, DateTime monday, DateTime month) {
    final colors = context.theme.colors;
    final chosen = widget.onRange == null && sameDay(monday, mondayOf(widget.value));
    return Container(
      height: _row,
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: DecoratedBox(
        decoration: BoxDecoration(color: chosen ? colors.muted.withValues(alpha: 0.6) : null, borderRadius: BorderRadius.circular(SchulyRadii.base)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: _weekWidth,
              child: Center(child: Text('${isoWeek(monday)}', style: context.theme.typography.body.xs2.copyWith(color: colors.mutedForeground.withValues(alpha: 0.6)))),
            ),
            for (var d = 0; d < 7; d++) Expanded(child: _day(context, DateTime(monday.year, monday.month, monday.day + d), month)),
          ],
        ),
      ),
    );
  }

  Widget _day(BuildContext context, DateTime day, DateTime month) {
    final colors = context.theme.colors;
    final now = DateTime.now();
    final from = sameDay(day, widget.value), until = sameDay(day, _until);
    final chosen = from || until;
    final within = !day.isBefore(dayOf(widget.value)) && !day.isAfter(dayOf(_until)) && !(from && until);
    final today = sameDay(day, now);
    final allowed = !day.isBefore(dayOf(widget.first)) && !day.isAfter(dayOf(widget.last));
    final mark = widget.marks?.call(day);
    final faint = !allowed || day.month != month.month;
    final color = chosen ? colors.primaryForeground : (today ? context.tokens.ink : (faint && !within ? colors.mutedForeground.withValues(alpha: 0.45) : (day.weekday > 5 ? colors.mutedForeground : colors.foreground)));
    return FTappable(
      onPress: allowed
          ? () {
              HapticFeedback.selectionClick();
              widget.onPick(day);
            }
          : null,
      selected: chosen,
      semanticsLabel: Dates(context).dayLong(day),
      excludeSemantics: true,
      behavior: HitTestBehavior.opaque,
      child: Container(
        // The band under a range, round where it begins, ends, or meets the edge of the week.
        decoration: BoxDecoration(
          color: within ? colors.foreground.withValues(alpha: 0.12) : null,
          borderRadius: BorderRadius.horizontal(left: Radius.circular(from || day.weekday == DateTime.monday ? SchulyRadii.base : 0), right: Radius.circular(until || day.weekday == DateTime.sunday ? SchulyRadii.base : 0)),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (chosen) Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(color: colors.primary, borderRadius: BorderRadius.circular(SchulyRadii.base)))),
            Text('${day.day}', style: context.theme.typography.body.sm.copyWith(height: 1.2, color: color, fontWeight: chosen || today ? FontWeight.w600 : FontWeight.w500)),
            if (mark != null && !faint) Positioned(bottom: 4, child: Container(width: 4, height: 4, decoration: BoxDecoration(shape: BoxShape.circle, color: chosen ? colors.primaryForeground : mark))),
          ],
        ),
      ),
    );
  }
}

/// A drag in any direction that starts sooner than a scroll does, so it wins over one.
class _DayDrag extends PanGestureRecognizer {
  _DayDrag({super.debugOwner});

  @override
  bool hasSufficientGlobalDistanceToAccept(PointerDeviceKind pointerDeviceKind, double? deviceTouchSlop) => globalDistanceMoved.abs() > 10;
}

/// The dropdown's list, opened on the chosen entry.
class _MenuCard extends StatefulWidget {
  const _MenuCard({super.key, required this.width, required this.labels, required this.selected, required this.onPick});

  final double width;
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onPick;

  static const double _item = 38;
  static const double _height = 5.5 * _item;

  @override
  State<_MenuCard> createState() => _MenuCardState();
}

class _MenuCardState extends State<_MenuCard> {
  late final ScrollController _scroll = ScrollController(initialScrollOffset: ((widget.selected - 2) * _MenuCard._item).clamp(0, (widget.labels.length * _MenuCard._item + 8 - _MenuCard._height).clamp(0, double.infinity)).toDouble());

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    return Entrance(
      duration: Motion.fast,
      builder: (context, t) => Opacity(
        opacity: t,
        child: Container(
          width: widget.width,
          height: (widget.labels.length * _MenuCard._item + 8).clamp(0, _MenuCard._height),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: Color.alphaBlend(colors.foreground.withValues(alpha: 0.06), context.tokens.card),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: context.tokens.input),
          ),
          child: ListView.builder(
            controller: _scroll,
            padding: const EdgeInsets.all(4),
            itemExtent: _MenuCard._item,
            itemCount: widget.labels.length,
            itemBuilder: (context, i) => FTappable(
              onPress: () => widget.onPick(i),
              selected: i == widget.selected,
              behavior: HitTestBehavior.opaque,
              child: Container(
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    Expanded(child: Text(widget.labels[i], style: context.theme.typography.body.sm.copyWith(fontWeight: i == widget.selected ? FontWeight.w600 : FontWeight.w400))),
                    if (i == widget.selected) Icon(FLucideIcons.check, size: 15, color: context.tokens.ink),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
