import 'dart:ui' show lerpDouble;

import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import '../core/ui/kit.dart';
import '../core/ui/motion.dart';

/// The room the tab bar takes above the home indicator.
const double kNavBar = 72;

/// The tab bar: icons on the page itself, without an edge, and a pill that slides to the open tab, stretching on the way.
class SchulyNavBar extends StatefulWidget {
  const SchulyNavBar({super.key, required this.index, required this.onChange, required this.items});

  final int index;
  final ValueChanged<int> onChange;

  /// What each tab shows for its colour, and its name for screen readers.
  final List<(Widget Function(Color color), String)> items;

  @override
  State<SchulyNavBar> createState() => _SchulyNavBarState();
}

class _SchulyNavBarState extends State<SchulyNavBar> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 420), value: 1);
  late double _from = widget.index.toDouble();

  static const double _pillWidth = 64;
  static const double _pillHeight = 46;

  /// The leading edge runs ahead of the trailing one.
  (double, double) _edges(double t) {
    final to = widget.index.toDouble();
    final ahead = phase(t, 0, 0.7), behind = phase(t, 0.14, 1);
    return to >= _from ? (lerpDouble(_from, to, behind)!, lerpDouble(_from, to, ahead)!) : (lerpDouble(_from, to, ahead)!, lerpDouble(_from, to, behind)!);
  }

  @override
  void didUpdateWidget(covariant SchulyNavBar old) {
    super.didUpdateWidget(old);
    if (old.index == widget.index) return;
    _from = old.index.toDouble();
    Motion.reduced(context) ? _c.value = 1 : _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    return SizedBox(
      height: kNavBar,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: kGutter - 4),
        child: LayoutBuilder(builder: (context, box) {
          final slot = box.maxWidth / widget.items.length;
          final pill = _pillWidth.clamp(0.0, slot);
          return AnimatedBuilder(
            animation: _c,
            builder: (context, _) {
              final (left, right) = _edges(_c.value);
              return Stack(
                alignment: Alignment.center,
                children: [
                  Positioned(
                    left: left * slot + (slot - pill) / 2,
                    width: (right - left) * slot + pill,
                    height: _pillHeight,
                    child: DecoratedBox(decoration: BoxDecoration(color: colors.muted, borderRadius: BorderRadius.circular(_pillHeight / 2))),
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (i, (icon, label)) in widget.items.indexed)
                        Expanded(
                          child: Semantics(
                            button: true,
                            selected: i == widget.index,
                            label: label,
                            excludeSemantics: true,
                            onTap: () => widget.onChange(i),
                            child: FTappable(
                              behavior: HitTestBehavior.opaque,
                              onPress: () {
                                if (i != widget.index) HapticFeedback.selectionClick();
                                widget.onChange(i);
                              },
                              child: Center(
                                child: icon(i == widget.index
                                    ? Color.lerp(colors.mutedForeground, colors.foreground, _c.value)!
                                    : (i == _from.round() ? Color.lerp(colors.foreground, colors.mutedForeground, _c.value)! : colors.mutedForeground)),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              );
            },
          );
        }),
      ),
    );
  }
}

/// The tabs' pages. A page is built when its tab is first opened and then kept; switching fades the old page out and
/// brings the new one in from the side its tab is on.
class TabPages extends StatefulWidget {
  const TabPages({super.key, required this.index, required this.children});

  final int index;
  final List<Widget> children;

  @override
  State<TabPages> createState() => _TabPagesState();
}

class _TabPagesState extends State<TabPages> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 380), value: 1)..addStatusListener((_) => setState(() {}));
  late int _from = widget.index;
  late final Set<int> _opened = {widget.index};

  @override
  void didUpdateWidget(covariant TabPages old) {
    super.didUpdateWidget(old);
    if (old.index == widget.index) return;
    _from = old.index;
    _opened.add(widget.index);
    Motion.reduced(context) ? _c.value = 1 : _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final side = widget.index >= _from ? 1.0 : -1.0;
    return Stack(
      fit: StackFit.expand,
      children: [
        for (final (i, page) in widget.children.indexed)
          if (_opened.contains(i))
            KeyedSubtree(
              key: ValueKey(i),
              child: Offstage(
                offstage: i != widget.index && !(i == _from && _c.isAnimating),
                child: TickerMode(
                  enabled: i == widget.index,
                  child: IgnorePointer(
                    ignoring: i != widget.index,
                    child: ExcludeSemantics(
                      excluding: i != widget.index,
                      child: AnimatedBuilder(
                        animation: _c,
                        child: page,
                        builder: (context, child) {
                          final current = i == widget.index;
                          final v = current ? phase(_c.value, 0.24, 1) : 1 - phase(_c.value, 0, 0.26, Curves.easeOut);
                          return Opacity(opacity: v, child: Transform.translate(offset: Offset(current ? side * 28 * (1 - v) : -side * 14 * (1 - v), 0), child: child));
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ),
      ],
    );
  }
}
