import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import '../../domain/school_days.dart';
import '../core/dates.dart';
import '../core/theme/schuly_theme.dart';
import '../core/ui/motion.dart';

/// Where the strip stands: the week in view, in parts of a week while it is being swiped, and the chosen column.
typedef StripPosition = ({double week, double column});

/// The week's days in a row, with a marker on the chosen one. It follows the pages below as they are dragged: the
/// marker slides from day to day, and past Friday the next week moves in.
class DayStrip extends StatelessWidget {
  const DayStrip({super.key, required this.position, required this.days, required this.today, required this.marks, required this.inset, required this.onPick, required this.onWeek});

  final ValueListenable<StripPosition> position;
  final SchoolDays days;
  final DateTime today;

  /// The colour of the dot under a day (a test, an event), or null.
  final Color? Function(DateTime day) marks;

  /// Room on the left, so the days stand over the columns of the week view.
  final double inset;
  final ValueChanged<DateTime> onPick;

  /// A swipe on the strip itself: a week on (1) or back (-1).
  final ValueChanged<int> onWeek;

  static const double height = 66;
  static const double _markerHeight = 58;

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragEnd: (d) {
          final v = d.primaryVelocity ?? 0;
          if (v.abs() > 150) onWeek(v < 0 ? 1 : -1);
        },
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: inset),
          duration: Motion.of(context, Motion.base),
          curve: Motion.ease,
          builder: (context, inset, _) => Padding(
            padding: EdgeInsets.only(left: inset),
            child: SizedBox(
              height: height,
              child: LayoutBuilder(
                builder: (context, box) => ValueListenableBuilder(
                  valueListenable: position,
                  builder: (context, at, _) {
                    final width = box.maxWidth, column = width / days.perWeek;
                    final marker = column.clamp(0.0, 52.0);
                    final first = at.week.floor();
                    return ClipRect(
                      child: Stack(
                        children: [
                          Positioned(
                            left: at.column * column + (column - marker) / 2,
                            top: 0,
                            width: marker,
                            height: _markerHeight,
                            child: DecoratedBox(decoration: BoxDecoration(color: context.theme.colors.primary, borderRadius: BorderRadius.circular(18))),
                          ),
                          for (final w in [first, if (at.week > first) first + 1])
                            Positioned(
                              left: (w - at.week) * width,
                              width: width,
                              top: 0,
                              bottom: 0,
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  for (var i = 0; i < days.perWeek; i++)
                                    Expanded(child: _Day(day: days.dayAt(w * days.perWeek + i), today: today, mark: marks, chosen: 1 - ((w - at.week) * days.perWeek + i - at.column).abs().clamp(0.0, 1.0), onPick: onPick)),
                                ],
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      );
}

class _Day extends StatelessWidget {
  const _Day({required this.day, required this.today, required this.mark, required this.chosen, required this.onPick});

  final DateTime day;
  final DateTime today;
  final Color? Function(DateTime day) mark;

  /// How much of the marker is on this day, 0 to 1.
  final double chosen;
  final ValueChanged<DateTime> onPick;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final dates = Dates(context);
    final isToday = sameDay(day, today);
    final on = colors.primaryForeground;
    final color = mark(day);
    return FTappable(
      onPress: () => onPick(day),
      selected: chosen > 0.5,
      semanticsLabel: dates.dayLong(day),
      behavior: HitTestBehavior.opaque,
      child: Column(
        children: [
          const SizedBox(height: 9),
          Text(dates.weekdayShort(day), style: typography.body.xs2.copyWith(height: 1.2, color: Color.lerp(colors.mutedForeground, on.withValues(alpha: 0.7), chosen))),
          Text('${day.day}', style: typography.body.lg.copyWith(height: 1.25, fontWeight: FontWeight.w600, color: Color.lerp(isToday ? context.tokens.ink : colors.foreground, on, chosen))),
          const SizedBox(height: 3),
          Container(width: 5, height: 5, decoration: BoxDecoration(shape: BoxShape.circle, color: color == null ? null : Color.lerp(color, on, chosen))),
        ],
      ),
    );
  }
}
