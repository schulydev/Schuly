import 'package:flutter/widgets.dart';

/// The app's motion: one curve (the website's `--ease`), three speeds, and nothing moves when the system asks for less motion.
abstract final class Motion {
  static const Curve ease = Cubic(0.22, 1, 0.36, 1);
  static const Duration fast = Duration(milliseconds: 180);
  static const Duration base = Duration(milliseconds: 340);
  static const Duration slow = Duration(milliseconds: 620);

  static bool reduced(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  static Duration of(BuildContext context, Duration duration) => reduced(context) ? Duration.zero : duration;
}

/// The part of [t] between [from] and [to], eased.
double phase(double t, double from, double to, [Curve curve = Motion.ease]) => curve.transform(((t - from) / (to - from)).clamp(0.0, 1.0));

/// Rises into place once, when first built. [order] staggers the items of a page.
class RiseIn extends StatefulWidget {
  const RiseIn({super.key, this.order = 0, required this.child});

  final int order;
  final Widget child;

  @override
  State<RiseIn> createState() => _RiseInState();
}

class _RiseInState extends State<RiseIn> with SingleTickerProviderStateMixin {
  // Past the eighth item everything is below the fold, so the wait stops growing.
  late final int _delay = 45 * widget.order.clamp(0, 8);
  late final AnimationController _c = AnimationController(vsync: this, duration: Duration(milliseconds: 420 + _delay));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) {
      _c.value = 1;
    } else if (_c.isDismissed) {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        child: widget.child,
        builder: (context, child) {
          final v = phase(_c.value, _delay / (420 + _delay), 1);
          return Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 14 * (1 - v)), child: child));
        },
      );
}

/// Runs [builder] from 0 to 1 when first built, and again whenever [replay] changes.
class Entrance extends StatefulWidget {
  const Entrance({super.key, this.replay, this.duration = Motion.slow, required this.builder});

  final Object? replay;
  final Duration duration;
  final Widget Function(BuildContext context, double t) builder;

  @override
  State<Entrance> createState() => _EntranceState();
}

class _EntranceState extends State<Entrance> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: widget.duration);

  void _play() => Motion.reduced(context) ? _c.value = 1 : _c.forward(from: 0);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.isDismissed) _play();
  }

  @override
  void didUpdateWidget(covariant Entrance old) {
    super.didUpdateWidget(old);
    if (old.replay != widget.replay) _play();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(animation: _c, builder: (context, _) => widget.builder(context, _c.value));
}

/// A number that runs to its value, and from the old one to a new one.
class CountTo extends StatelessWidget {
  const CountTo(this.value, {super.key, required this.format, this.style});

  final double value;
  final String Function(double) format;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 1, end: value),
        duration: Motion.of(context, const Duration(milliseconds: 900)),
        curve: Motion.ease,
        // Screen readers get the value, not the count.
        builder: (context, v, _) => Text(format(v), style: style, semanticsLabel: format(value)),
      );
}

/// Swaps its child with a short fade when the child's key changes.
class FadeSwap extends StatelessWidget {
  const FadeSwap({super.key, required this.child, this.alignment = Alignment.topLeft});

  final Widget child;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
        duration: Motion.of(context, Motion.base),
        reverseDuration: Motion.of(context, const Duration(milliseconds: 90)),
        switchInCurve: Motion.ease,
        layoutBuilder: (current, previous) => Stack(alignment: alignment, children: [...previous, ?current]),
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: SlideTransition(position: Tween(begin: const Offset(0, 0.02), end: Offset.zero).animate(animation), child: child),
        ),
        child: child,
      );
}

/// Shows or hides its child by unfolding it.
class Unfold extends StatelessWidget {
  const Unfold({super.key, required this.open, required this.child});

  final bool open;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(end: open ? 1 : 0),
        duration: Motion.of(context, Motion.base),
        curve: Motion.ease,
        child: child,
        builder: (context, v, child) => v == 0 ? const SizedBox(width: double.infinity) : ClipRect(child: Align(alignment: Alignment.topCenter, heightFactor: v, child: Opacity(opacity: v, child: child))),
      );
}
