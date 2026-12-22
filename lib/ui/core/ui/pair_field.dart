import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import '../theme/schuly_theme.dart';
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

/// A month to pick one day from, as wide as the room it has, weeks starting on Monday.
class DayPicker extends StatelessWidget {
  const DayPicker({super.key, required this.value, required this.first, required this.last, required this.onPick});

  final DateTime value;
  final DateTime first;
  final DateTime last;
  final ValueChanged<DateTime> onPick;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) => FCalendar.grid(
          selectionControl: FDateSelectionControl.liftedSingle(value: value, toggleable: false, onChange: (d) => d == null ? null : onPick(DateTime(d.year, d.month, d.day))),
          control: FGridCalendarControl(initial: value, start: first, end: last),
          style: .delta(
            decoration: const .value(BoxDecoration()),
            padding: const .value(EdgeInsets.zero),
            dayPickerStyle: .delta(daySize: Size(box.maxWidth / 7, 40), firstDayOfWeek: () => DateTime.monday),
          ),
        ),
      );
}
