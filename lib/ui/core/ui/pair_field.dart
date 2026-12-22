import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import '../dates.dart';
import '../theme/schuly_theme.dart';
import 'month_calendar.dart';
import 'motion.dart';

/// Two fields side by side, such as from and until, whose picker unfolds below both and takes their whole width: the same
/// place and size whichever one is open.
class PairField extends StatefulWidget {
  const PairField({super.key, required this.labels, required this.values, required this.picker, this.onOpen});

  final (String, String) labels;

  /// What the fields show; null for one that is still empty.
  final (String?, String?) values;

  /// The picker for the first (0) or second (1) field. It calls the function it gets once the choice is made.
  final Widget Function(BuildContext context, int field, VoidCallback close) picker;
  final ValueChanged<int>? onOpen;

  @override
  State<PairField> createState() => _PairFieldState();
}

class _PairFieldState extends State<PairField> {
  int? _open;

  /// Stays on the last open field, so its picker folds away with its content.
  int _shown = 0;

  void _toggle(int field) {
    FocusScope.of(context).unfocus();
    if (_open != field) widget.onOpen?.call(field);
    setState(() {
      _open = _open == field ? null : field;
      _shown = field;
    });
  }

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            spacing: 10,
            children: [
              Expanded(child: _box(context, 0, widget.labels.$1, widget.values.$1)),
              Expanded(child: _box(context, 1, widget.labels.$2, widget.values.$2)),
            ],
          ),
          Unfold(
            open: _open != null,
            child: Padding(
              padding: const EdgeInsets.only(top: 10),
              child: KeyedSubtree(key: ValueKey(_shown), child: widget.picker(context, _shown, () => setState(() => _open = null))),
            ),
          ),
        ],
      );

  Widget _box(BuildContext context, int field, String label, String? value) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final open = _open == field;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        Text(label, style: typography.body.sm.copyWith(fontWeight: FontWeight.w500)),
        FTappable(
          onPress: () => _toggle(field),
          semanticsLabel: '$label ${value ?? ''}',
          semanticsExpanded: open,
          child: AnimatedContainer(
            duration: Motion.of(context, Motion.fast),
            height: 50,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(color: colors.background, borderRadius: BorderRadius.circular(SchulyRadii.field), border: Border.all(color: open ? colors.mutedForeground : context.tokens.input)),
            child: Row(
              children: [
                Expanded(child: Text(value ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: typography.body.md)),
                AnimatedRotation(turns: open ? 0.5 : 0, duration: Motion.of(context, Motion.base), curve: Motion.ease, child: Icon(FLucideIcons.chevronDown, size: 16, color: colors.mutedForeground)),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// A first and a last day. Either field opens the same calendar: a tap sets that field's day, and a drag over days sets
/// both. A day on the wrong side of the other one takes that along.
class DateRangeField extends StatelessWidget {
  const DateRangeField({super.key, required this.labels, required this.from, required this.until, required this.first, required this.last, required this.onChanged});

  final (String, String) labels;
  final DateTime from;
  final DateTime until;
  final DateTime first;
  final DateTime last;
  final void Function(DateTime from, DateTime until) onChanged;

  @override
  Widget build(BuildContext context) {
    final format = Dates(context).fieldFormat;
    return PairField(
      labels: labels,
      values: (format.format(from), format.format(until)),
      picker: (context, field, close) => MonthCalendar(
        value: from,
        until: until,
        focus: field == 0 ? from : until,
        first: first,
        last: last,
        onPick: (d) {
          field == 0 ? onChanged(d, until.isBefore(d) ? d : until) : onChanged(from.isAfter(d) ? d : from, d);
          close();
        },
        onRange: (a, b, {required done}) {
          onChanged(a, b);
          if (done) close();
        },
      ),
    );
  }
}
