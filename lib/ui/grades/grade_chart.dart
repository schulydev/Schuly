import 'dart:ui' show lerpDouble;

import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';
import 'package:schuly_api/schuly_api.dart';

import '../../domain/grade_math.dart';
import '../../domain/grade_report.dart';
import '../../domain/grade_scale.dart';
import '../../l10n/app_localizations.dart';
import '../core/dates.dart';
import '../core/theme/schuly_theme.dart';
import '../core/ui/kit.dart';
import '../core/ui/motion.dart';

/// The grade chart: one card, one grade line for all subjects. Every subject is a row with a dot per grade and a tick
/// for its average; the dashed line at 4 runs through all of them, and each line is red where it fails. A tap unfolds a
/// subject: each dot falls from the shared line onto a line of its own, at the same grade, next to its exam.
class GradeChart extends StatefulWidget {
  const GradeChart({super.key, required this.subjects, required this.replay, required this.onExam});

  final List<SubjectResult> subjects;

  /// Changes when other subjects are shown (another semester or class), which plays the entrance again.
  final String replay;
  final void Function(ExamDto exam) onExam;

  @override
  State<GradeChart> createState() => _GradeChartState();
}

const double _pad = 16;

class _GradeChartState extends State<GradeChart> {
  String? _open;

  @override
  void didUpdateWidget(covariant GradeChart old) {
    super.didUpdateWidget(old);
    if (old.replay != widget.replay) _open = null;
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final colors = context.theme.colors;
    final tokens = context.tokens;
    final scale = GradeScale.fitting([
      for (final s in widget.subjects) ...[
        ?s.exact,
        ?s.grade,
        for (final r in s.rows) if (isGradedScore(r.score)) r.score,
      ],
    ]);
    return DecoratedBox(
      decoration: BoxDecoration(color: tokens.card, borderRadius: BorderRadius.circular(SchulyRadii.card), border: Border.all(color: colors.border)),
      child: Entrance(
        replay: widget.replay,
        duration: const Duration(milliseconds: 1100),
        builder: (context, enter) => CustomPaint(
          painter: _PassLine(scale: scale, color: colors.mutedForeground.withValues(alpha: 0.45)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 6),
              for (final (i, s) in widget.subjects.indexed)
                SubjectRow(
                  key: ValueKey('${widget.replay}|${s.key}'),
                  subject: s,
                  scale: scale,
                  // Each row starts a little after the one above it.
                  enter: phase(enter, 0.06 * i.clamp(0, 7), 0.06 * i.clamp(0, 7) + 0.55),
                  open: _open == s.key,
                  onPress: () => setState(() => _open = _open == s.key ? null : s.key),
                  onExam: widget.onExam,
                ),
              _Axis(scale: scale),
              Container(height: 1, color: colors.border),
              Padding(
                padding: const EdgeInsets.fromLTRB(_pad, 11, _pad, 12),
                child: Wrap(
                  spacing: 16,
                  runSpacing: 6,
                  children: [
                    _Legend(mark: Container(width: 9, height: 9, decoration: BoxDecoration(color: tokens.good, shape: BoxShape.circle)), label: t.gradesLegendYours),
                    _Legend(mark: Container(width: 3, height: 13, decoration: BoxDecoration(color: colors.foreground, borderRadius: BorderRadius.circular(2))), label: t.gradesLegendAverage),
                    // Its rings are on the lines of an unfolded subject.
                    if (widget.subjects.any((s) => s.rows.any((r) => isGradedScore(r.exam.classAverage))))
                      _Legend(mark: Container(width: 9, height: 9, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: colors.mutedForeground, width: 1.5))), label: t.gradesLegendClass),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.mark, required this.label});

  final Widget mark;
  final String label;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, spacing: 7, children: [mark, Text(label, style: context.theme.typography.body.xs2.copyWith(color: context.theme.colors.mutedForeground))]);
}

/// The whole grades under the rows, 4 in the text colour as it is the one that decides.
class _Axis extends StatelessWidget {
  const _Axis({required this.scale});

  final GradeScale scale;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    return ExcludeSemantics(
      child: SizedBox(
        height: 30,
        child: LayoutBuilder(
          builder: (context, box) => Stack(
            children: [
              for (final g in scale.ticks)
                Positioned(
                  left: _pad + scale.at(g) * (box.maxWidth - 2 * _pad) - 10,
                  width: 20,
                  top: 6,
                  child: Container(
                    color: g == GradeScale.pass ? context.tokens.card : null,
                    child: Text('$g', textAlign: TextAlign.center, style: context.theme.typography.body.xs2.copyWith(fontWeight: g == GradeScale.pass ? FontWeight.w600 : null, color: g == GradeScale.pass ? colors.foreground : colors.mutedForeground)),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The dashed line at 4, behind all rows.
class _PassLine extends CustomPainter {
  const _PassLine({required this.scale, required this.color});

  final GradeScale scale;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    // Ends above the axis numbers and the legend.
    final bottom = size.height - 66;
    final x = _pad + scale.at(GradeScale.pass) * (size.width - 2 * _pad);
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (var y = 8.0; y < bottom; y += 7) {
      canvas.drawLine(Offset(x, y), Offset(x, y + 3), paint);
    }
  }

  @override
  bool shouldRepaint(_PassLine old) => old.scale.start != scale.start || old.color != color;
}

/// One subject: name, count and average on top, its grades on the line below, and unfolded a line per grade.
class SubjectRow extends StatelessWidget {
  const SubjectRow({super.key, required this.subject, required this.scale, required this.enter, required this.open, required this.onPress, required this.onExam});

  final SubjectResult subject;
  final GradeScale scale;

  /// How far the row has come in, 0 to 1: the dots spread out from the average.
  final double enter;
  final bool open;
  final VoidCallback onPress;
  final void Function(ExamDto exam) onExam;

  static const double _head = 60;
  static const double _track = 24;
  static const double _exam = 52;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final colors = context.theme.colors;
    final tokens = context.tokens;
    final typography = context.theme.typography;
    final rows = [...subject.rows]..sort((a, b) => (b.date ?? DateTime(0)).compareTo(a.date ?? DateTime(0)));
    final graded = rows.where((r) => isGradedScore(r.score)).length;
    final exact = subject.exact;
    final detail = [t.gradesCount(graded), if (graded > 1 && exact != null) '⌀ ${exact.toStringAsFixed(2)}'].join(' · ');

    return TweenAnimationBuilder<double>(
      tween: Tween(end: open && rows.isNotEmpty ? 1 : 0),
      duration: Motion.of(context, const Duration(milliseconds: 480)),
      curve: Motion.ease,
      builder: (context, unfold, _) {
        final height = _head + _track + 8 + unfold * (rows.length * _exam + 6);
        return SizedBox(
          height: height,
          child: LayoutBuilder(builder: (context, box) {
            final width = box.maxWidth - 2 * _pad;
            double x(num grade) => _pad + scale.at(grade) * width;
            final middle = x(exact ?? subject.grade ?? GradeScale.pass);
            final dots = [for (final r in rows) if (isGradedScore(r.score)) r];
            final radii = [for (final r in dots) dotRadius(r.weighting)];
            final levels = dotLevels([for (final r in dots) x(r.score)], 9);
            const lineY = _head + _track / 2;
            double examY(int row) => _head + _track + 8 + row * _exam * unfold;

            return Stack(
              clipBehavior: Clip.hardEdge,
              children: [
                // The exams, under their dots.
                if (unfold > 0)
                  for (final (i, r) in rows.indexed)
                    Positioned(
                      left: 0,
                      right: 0,
                      top: examY(i),
                      height: _exam,
                      child: Opacity(opacity: phase(unfold, 0.3, 1, Curves.easeOut), child: _ExamLine(row: r, scale: scale, onPress: () => onExam(r.exam))),
                    ),
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: _head + _track,
                  child: Semantics(
                    button: rows.isNotEmpty,
                    expanded: rows.isEmpty ? null : open,
                    child: FTappable(
                      style: const .delta(motion: FTappableMotion.none),
                      behavior: HitTestBehavior.opaque,
                      onPress: rows.isEmpty ? null : onPress,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(_pad, 13, _pad, 0),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // On the card's colour, so the line at 4 passes behind the words.
                                  _Masked(Text(subject.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: typography.body.md.copyWith(fontWeight: FontWeight.w500))),
                                  if (rows.isNotEmpty) _Masked(Text(detail, style: typography.body.xs2.copyWith(color: colors.mutedForeground))),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            GradePill(subject.grade),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                IgnorePointer(
                  child: Stack(
                    children: [
                      Positioned(left: _pad, right: _pad, top: lineY - 0.75, child: Container(height: 1.5, color: colors.foreground.withValues(alpha: 0.11))),
                      Positioned(left: _pad, width: scale.at(GradeScale.pass) * width, top: lineY - 0.75, child: Container(height: 1.5, color: tokens.bad.withValues(alpha: 0.35))),
                      // Report grades without exams still have their place on the line.
                      if (dots.isEmpty && subject.grade != null) _dot(context, middle, lineY, 5.5 * enter, subject.grade!),
                      for (final (i, r) in dots.indexed)
                        () {
                          final row = rows.indexOf(r);
                          // The last exam's dot sets off first, so the dots don't overtake each other.
                          final fall = phase(unfold, 0.0, 1, Curves.linear);
                          return _dot(
                            context,
                            lerpDouble(middle, x(r.score), enter)!,
                            lerpDouble(lineY + levels[i] * 6.0 * enter, examY(row) + _ExamLine.lineY, fall)!,
                            radii[i] * phase(enter, 0, 0.5),
                            r.score,
                          );
                        }(),
                      if (exact != null && graded > 1)
                        Positioned(
                          left: middle - 2.5,
                          top: lineY - 9 * enter,
                          child: Container(
                            width: 5,
                            height: 18 * enter,
                            decoration: BoxDecoration(color: colors.foreground, borderRadius: BorderRadius.circular(3), border: Border.all(color: tokens.card, width: 1)),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            );
          }),
        );
      },
    );
  }

  Widget _dot(BuildContext context, double x, double y, double r, num grade) => Positioned(
        left: x - r - 1.5,
        top: y - r - 1.5,
        child: Container(
          width: 2 * r + 3,
          height: 2 * r + 3,
          decoration: BoxDecoration(shape: BoxShape.circle, color: gradeDotColor(context, grade), border: Border.all(color: context.tokens.card, width: 1.5)),
        ),
      );
}

class _Masked extends StatelessWidget {
  const _Masked(this.child);

  final Widget child;

  @override
  Widget build(BuildContext context) => ColoredBox(color: context.tokens.card, child: Padding(padding: const EdgeInsets.only(right: 6), child: child));
}

/// An exam of an unfolded subject: its name, date and grade over its own line, with the class average as a ring.
class _ExamLine extends StatelessWidget {
  const _ExamLine({required this.row, required this.scale, required this.onPress});

  final ExamGrade row;
  final GradeScale scale;
  final VoidCallback onPress;

  static const double lineY = 34;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final graded = isGradedScore(row.score);
    final classAverage = row.exam.classAverage;
    final weight = row.weighting;
    final meta = [
      if (row.date != null) Dates(context).dayMonth(row.date!),
      if (weight != 1) t.gradesWeight(weight == weight.roundToDouble() ? weight.toStringAsFixed(0) : '$weight'),
    ].join(' · ');
    return FTappable(
      style: const .delta(motion: FTappableMotion.none),
      behavior: HitTestBehavior.opaque,
      onPress: onPress,
      builder: (context, states, _) => ColoredBox(
        color: states.contains(FTappableVariant.pressed) ? colors.muted.withValues(alpha: 0.6) : const Color(0x00000000),
        child: LayoutBuilder(
          builder: (context, box) => Stack(
            children: [
              Positioned(
                left: _pad,
                right: _pad,
                top: 4,
                child: Row(
                  children: [
                    Expanded(
                      child: Align(alignment: Alignment.centerLeft, child: _Masked(Text.rich(
                        TextSpan(children: [
                          TextSpan(text: row.exam.name),
                          if (meta.isNotEmpty) TextSpan(text: '  $meta', style: typography.body.xs2.copyWith(color: colors.mutedForeground)),
                        ]),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: typography.body.xs,
                      ))),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(width: 46, child: Text(graded ? gradeLabel(row.score) : '-', textAlign: TextAlign.center, style: typography.body.xs.copyWith(fontWeight: FontWeight.w600, color: graded ? gradeDotColor(context, row.score) : colors.mutedForeground))),
                  ],
                ),
              ),
              Positioned(left: _pad, right: _pad, top: lineY - 0.5, child: Container(height: 1, color: colors.border)),
              if (graded && isGradedScore(classAverage))
                Positioned(
                  left: _pad + scale.at(classAverage) * (box.maxWidth - 2 * _pad) - 4,
                  top: lineY - 4,
                  child: Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: context.tokens.card, border: Border.all(color: colors.mutedForeground, width: 1.5))),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The average's way through the semester as a small line, drawn from left to right.
class Sparkline extends StatelessWidget {
  const Sparkline(this.values, {super.key, this.width = 116, this.height = 40});

  final List<double> values;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: Entrance(
          replay: values.length,
          duration: const Duration(milliseconds: 1000),
          builder: (context, t) => CustomPaint(size: Size(width, height), painter: _SparkPainter(values, Motion.ease.transform(t), context.tokens.ink)),
        ),
      );
}

class _SparkPainter extends CustomPainter {
  const _SparkPainter(this.values, this.t, this.color);

  final List<double> values;
  final double t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final low = values.reduce((a, b) => a < b ? a : b), high = values.reduce((a, b) => a > b ? a : b);
    // Half a grade is the least the height stands for, so a flat semester looks flat.
    final range = (high - low).clamp(0.5, 5.0);
    final base = (high + low - range) / 2;
    const inset = 5.0;
    Offset at(int i) => Offset(inset + i / (values.length - 1) * (size.width - 2 * inset), size.height - inset - (values[i] - base) / range * (size.height - 2 * inset));
    final path = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i < values.length; i++) {
      final a = at(i - 1), b = at(i), mid = (a.dx + b.dx) / 2;
      path.cubicTo(mid, a.dy, mid, b.dy, b.dx, b.dy);
    }
    final metric = path.computeMetrics().first;
    final drawn = metric.extractPath(0, metric.length * t);
    final end = metric.getTangentForOffset(metric.length * t)!.position;
    final area = Path.from(drawn)
      ..lineTo(end.dx, size.height)
      ..lineTo(at(0).dx, size.height)
      ..close();
    canvas.drawPath(area, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [color.withValues(alpha: 0.22), color.withValues(alpha: 0)]).createShader(Offset.zero & size));
    canvas.drawPath(
      drawn,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(end, 3.5, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_SparkPainter old) => old.t != t || old.color != color || old.values != values;
}
