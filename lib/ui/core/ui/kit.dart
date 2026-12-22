import 'package:material_ui/material_ui.dart' show MaterialPageRoute, RefreshIndicator, SelectableText, showLicensePage;
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import '../../../domain/grade_math.dart';
import '../../../l10n/app_localizations.dart';
import '../theme/schuly_theme.dart';
import 'auth_image.dart';
import 'motion.dart';
import 'sheet.dart';

/// Small helpers around Forui's own widgets for the redesigned screens. Lists are [FTileGroup]s and [FTile]s, buttons
/// [FButton]s, tags and grade pills [FBadge]s, pictures [FAvatar]s; the theme in `schuly_theme.dart` gives them the
/// website's look. Only what Forui has no widget for is drawn here.

/// A full-screen route with the platform's page transition.
class SchulyRoute<T> extends MaterialPageRoute<T> {
  SchulyRoute({required super.builder});
}

/// Text the user can select and copy (error details).
class SelectableLabel extends StatelessWidget {
  const SelectableLabel(this.text, {super.key, this.style, this.textAlign});

  final String text;
  final TextStyle? style;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) => SelectableText(text, style: style, textAlign: textAlign);
}

/// The open-source licences page.
void openLicensePage(BuildContext context, String applicationName) => showLicensePage(context: context, applicationName: applicationName);

/// Every list on Home shows at most this many items; the rest lives on its own tab.
const int kHomeMaxItems = 3;

/// The horizontal page gutter.
const double kGutter = 18;

/// The height of the bar at the top that holds the school or the way back.
const double kTopBar = 56;

/// The page colour fading out over [height] towards the content, so lists run under the bars without an edge.
class EdgeFade extends StatelessWidget {
  const EdgeFade({super.key, required this.height, this.top = true, this.solid = 0.5});

  final double height;
  final bool top;

  /// The part that stays fully covered.
  final double solid;

  @override
  Widget build(BuildContext context) {
    final color = context.theme.colors.background;
    return IgnorePointer(
      child: Container(
        height: height,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: top ? Alignment.topCenter : Alignment.bottomCenter,
            end: top ? Alignment.bottomCenter : Alignment.topCenter,
            colors: [color, color, color.withValues(alpha: 0)],
            stops: [0, solid, 1],
          ),
        ),
      ),
    );
  }
}

/// A round 40 px control for the top bar: an icon, or an icon with a word.
class BarButton extends StatelessWidget {
  const BarButton({super.key, this.icon, this.label, this.trailing, this.semanticsLabel, this.filled = false, this.large = false, required this.onPress});

  final IconData? icon;
  final String? label;
  final IconData? trailing;
  final String? semanticsLabel;

  /// The page's main action, in the accent.
  final bool filled;

  /// 48 px, for a button that floats over a page.
  final bool large;
  final VoidCallback? onPress;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final size = large ? 48.0 : 40.0;
    final fg = filled ? colors.primaryForeground : (onPress == null ? colors.mutedForeground.withValues(alpha: 0.5) : colors.foreground);
    return FTappable(
      onPress: onPress,
      semanticsLabel: semanticsLabel,
      builder: (context, states, _) => AnimatedContainer(
        duration: Motion.of(context, Motion.fast),
        height: size,
        width: label == null ? size : null,
        padding: EdgeInsets.symmetric(horizontal: label == null ? 0 : (large ? 18 : 14)),
        decoration: BoxDecoration(
          color: filled ? colors.primary : (states.contains(FTappableVariant.pressed) ? Color.lerp(colors.muted, colors.foreground, 0.08) : colors.muted),
          borderRadius: BorderRadius.circular(size / 2),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: 6,
          children: [
            if (icon != null) Icon(icon, size: 18, color: fg),
            if (label != null) Flexible(child: Text(label!, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.theme.typography.body.sm.copyWith(color: fg, fontWeight: FontWeight.w500, height: 1))),
            if (trailing != null) Icon(trailing, size: 16, color: filled ? fg : colors.mutedForeground),
          ],
        ),
      ),
    );
  }
}

/// Banners for the top of whatever page is open, such as "Sign in again", which scroll with it.
class PageNotices extends InheritedWidget {
  const PageNotices({super.key, required this.notices, required super.child});

  final List<Widget> notices;

  static List<Widget> of(BuildContext context) => [for (final n in context.dependOnInheritedWidgetOfExactType<PageNotices>()?.notices ?? const <Widget>[]) Padding(padding: const EdgeInsets.only(top: 6, bottom: 8), child: n)];

  @override
  bool updateShouldNotify(PageNotices old) => old.notices.length != notices.length || notices.indexed.any((n) => n.$2 != old.notices[n.$1]);
}

/// A scrolling page body: pull to refresh, the gutter, and room for the bars it scrolls under, which the screen around
/// it announces as [MediaQueryData.padding].
class PageList extends StatelessWidget {
  const PageList({super.key, required this.onRefresh, required this.children, this.bottom = 24});

  final Future<void> Function() onRefresh;
  final List<Widget> children;
  final double bottom;

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.paddingOf(context);
    return RefreshIndicator(
      onRefresh: onRefresh,
      edgeOffset: inset.top,
      color: context.tokens.ink,
      backgroundColor: context.tokens.card,
      child: Stack(
        children: [
          ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(kGutter, inset.top, kGutter, bottom + inset.bottom),
            children: [...PageNotices.of(context), ...children],
          ),
          if (inset.top > 0) Positioned(top: 0, left: 0, right: 0, child: EdgeFade(height: inset.top + 14, solid: (inset.top - 8).clamp(0, 999) / (inset.top + 14))),
          if (inset.bottom > 0) Positioned(bottom: 0, left: 0, right: 0, child: EdgeFade(top: false, height: inset.bottom + 34, solid: (inset.bottom - 6).clamp(0, 999) / (inset.bottom + 34))),
        ],
      ),
    );
  }
}

/// The page's headline in the website's two lines: the title in white, and below it, just as large but dimmed, what the
/// page is showing. With [options] the second line opens a menu of them and carries a chevron; with [picker] it opens that instead.
class PageTitle extends StatelessWidget {
  const PageTitle(this.title, {super.key, this.second, this.options = const [], this.picker, this.trailing, this.bottom = 24});

  final String title;
  final String? second;
  final List<PickOption> options;

  /// What the second line opens in place of a menu, such as a calendar. It calls the function it gets to close.
  final Widget Function(BuildContext context, VoidCallback close)? picker;

  /// A control at the right end of the second line. Room is kept for it, so it may come and go.
  final Widget? trailing;
  final double bottom;

  @override
  Widget build(BuildContext context) {
    final opens = picker != null || options.length > 1;
    final colors = context.theme.colors;
    final style = context.theme.typography.body.xl2.copyWith(fontWeight: FontWeight.w600, letterSpacing: -1.1);
    final dim = Color.lerp(colors.mutedForeground, colors.background, 0.28)!;
    final line = second == null
        ? null
        : FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              children: [
                FadeSwap(alignment: Alignment.centerLeft, child: Text(second!, key: ValueKey(second), maxLines: 1, style: style.copyWith(color: dim))),
                if (opens) Padding(padding: const EdgeInsets.only(left: 6, top: 3), child: Icon(FLucideIcons.chevronDown, size: 22, color: dim)),
              ],
            ),
          );
    return Padding(
      padding: EdgeInsets.fromLTRB(0, 10, 0, bottom),
      child: Stack(
        children: [
          Padding(
            padding: EdgeInsets.only(right: trailing == null ? 0 : 112),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: style),
                if (line != null)
                  if (picker != null)
                    PopUnder(content: picker!, builder: (context, toggle) => FTappable(onPress: toggle, child: line))
                  else if (opens)
                    PickMenu(options: options, builder: (context, toggle) => FTappable(onPress: toggle, child: line))
                  else
                    line,
              ],
            ),
          ),
          if (trailing != null) Positioned(right: 0, bottom: 0, child: trailing!),
        ],
      ),
    );
  }
}

/// The bar of a pushed screen without a headline: the round way back, the title and an optional action.
class PageBar extends StatelessWidget {
  const PageBar({super.key, required this.title, required this.onBack, this.action});

  final String title;
  final VoidCallback onBack;
  final Widget? action;

  @override
  Widget build(BuildContext context) => SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(kGutter, 8, kGutter, 12),
          child: Row(
            spacing: 14,
            children: [
              BarButton(icon: FLucideIcons.arrowLeft, semanticsLabel: AppLocalizations.of(context)!.back, onPress: onBack),
              Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.theme.typography.body.lg.copyWith(fontWeight: FontWeight.w600, letterSpacing: -0.4))),
              ?action,
            ],
          ),
        ),
      );
}

/// One choice of a [PickMenu].
typedef PickOption = ({String label, bool selected, VoidCallback onPick});

/// Opens a menu of [options] right under [child].
class PickMenu extends StatefulWidget {
  const PickMenu({super.key, required this.options, required this.builder, this.end = false});

  final List<PickOption> options;
  final Widget Function(BuildContext context, VoidCallback toggle) builder;

  /// Lines the menu up with the child's right edge instead of its left one.
  final bool end;

  @override
  State<PickMenu> createState() => _PickMenuState();
}

class _PickMenuState extends State<PickMenu> with SingleTickerProviderStateMixin {
  late final FPopoverController _menu = FPopoverController(vsync: this);

  @override
  void dispose() {
    _menu.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FPopoverMenu.tiles(
        control: FPopoverControl.managed(controller: _menu),
        menuAnchor: widget.end ? AlignmentDirectional.topEnd : AlignmentDirectional.topStart,
        childAnchor: widget.end ? AlignmentDirectional.bottomEnd : AlignmentDirectional.bottomStart,
        spacing: const FPortalSpacing(8),
        menu: [
          FTileGroup(
            children: [
              for (final o in widget.options)
                FTile(
                  title: Text(o.label),
                  suffix: Icon(FLucideIcons.check, size: 18, color: o.selected ? context.tokens.ink : const Color(0x00000000)),
                  onPress: () {
                    _menu.hide();
                    if (!o.selected) o.onPick();
                  },
                ),
            ],
          ),
        ],
        builder: (context, controller, _) => widget.builder(context, controller.toggle),
      );
}

/// Opens [content] in a card right under its child.
class PopUnder extends StatefulWidget {
  const PopUnder({super.key, required this.content, required this.builder});

  final Widget Function(BuildContext context, VoidCallback close) content;
  final Widget Function(BuildContext context, VoidCallback toggle) builder;

  @override
  State<PopUnder> createState() => _PopUnderState();
}

class _PopUnderState extends State<PopUnder> with SingleTickerProviderStateMixin {
  late final FPopoverController _controller = FPopoverController(vsync: this);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FPopover(
        control: FPopoverControl.managed(controller: _controller),
        popoverAnchor: AlignmentDirectional.topStart,
        childAnchor: AlignmentDirectional.bottomStart,
        spacing: const FPortalSpacing(8),
        popoverBuilder: (context, _) => Padding(padding: const EdgeInsets.all(12), child: widget.content(context, _controller.hide)),
        builder: (context, _, _) => widget.builder(context, _controller.toggle),
      );
}

/// A section heading with an optional text link on the right.
class SectionHead extends StatelessWidget {
  const SectionHead(this.title, {super.key, this.link, this.onLink, this.top = 34});

  final String title;
  final String? link;
  final VoidCallback? onLink;
  final double top;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(top: top, bottom: 10),
        child: Row(
          children: [
            Expanded(child: Text(title, style: context.theme.typography.body.lg.copyWith(fontWeight: FontWeight.w600, letterSpacing: -0.3))),
            if (link != null) TextLink(link!, onPress: onLink),
          ],
        ),
      );
}

/// A ghost [FButton] in muted text, for "All grades", "Switch" and the like.
class TextLink extends StatelessWidget {
  const TextLink(this.text, {super.key, this.onPress});

  final String text;
  final VoidCallback? onPress;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    return FButton(
      onPress: onPress,
      variant: .ghost,
      mainAxisSize: MainAxisSize.min,
      style: .delta(
        contentStyle: .delta(
          constraints: const BoxConstraints(minHeight: 32),
          padding: const .value(EdgeInsets.symmetric(horizontal: 6)),
          textStyle: .delta([.all(.delta(fontSize: 13, color: colors.mutedForeground))]),
        ),
      ),
      child: Text(text),
    );
  }
}

/// The label of a button in the destructive colour.
FButtonStyleDelta dangerLabel(BuildContext context) => .delta(contentStyle: .delta(textStyle: .delta([.all(.delta(color: context.theme.colors.destructive))])));

/// A small uppercase label.
class Eyebrow extends StatelessWidget {
  const Eyebrow(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) =>
      Text(text.toUpperCase(), style: context.theme.typography.body.xs2.copyWith(fontWeight: FontWeight.w600, color: context.theme.colors.mutedForeground, letterSpacing: 0.5));
}

/// The chevron on a row that opens something.
Widget chevron() => const Icon(FLucideIcons.chevronRight);

/// A tinted [FBadge]: grade pills and the "Now", "Test" and "Event" tags.
class Tag extends StatelessWidget {
  const Tag(this.text, {super.key, required this.color, required this.background, this.large = false, this.minWidth = 0});

  final String text;
  final Color color;
  final Color background;
  final bool large;
  final double minWidth;

  @override
  Widget build(BuildContext context) {
    final typography = context.theme.typography;
    return ConstrainedBox(
      constraints: BoxConstraints(minWidth: minWidth),
      child: FBadge(
        style: .delta(
          decoration: .value(BoxDecoration(color: background, borderRadius: BorderRadius.circular(large ? 16 : (minWidth > 0 ? SchulyRadii.md : SchulyRadii.sm)))),
          labelTextStyle: .value(large
              ? typography.body.xl2.copyWith(color: color, fontWeight: FontWeight.w600, height: 1.2)
              : typography.body.xs2.copyWith(color: color, fontWeight: FontWeight.w600, fontSize: minWidth > 0 ? 13 : 11, height: minWidth > 0 ? 1.4 : 1.35)),
          padding: .value(large ? const EdgeInsets.symmetric(horizontal: 14, vertical: 8) : (minWidth > 0 ? const EdgeInsets.symmetric(horizontal: 9, vertical: 3) : const EdgeInsets.symmetric(horizontal: 7, vertical: 1))),
        ),
        child: Center(widthFactor: 1, child: Text(text)),
      ),
    );
  }
}

/// A grade pill in its tone: green from 5, neutral from 4.5, amber from 4, red below.
class GradePill extends StatelessWidget {
  const GradePill(this.grade, {super.key, this.large = false});

  final num? grade;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final colors = context.theme.colors;
    final g = grade;
    final graded = isGradedScore(g);
    final (fg, bg) = !graded
        ? (colors.mutedForeground, colors.muted)
        : switch (gradeTone(g!)) {
            GradeTone.good => (t.good, t.goodBackground),
            GradeTone.ok => (t.ok, colors.muted),
            GradeTone.warn => (t.warn, t.warnBackground),
            GradeTone.bad => (t.bad, t.badBackground),
          };
    return Tag(graded ? gradeLabel(g!) : '-', color: fg, background: bg, large: large, minWidth: large ? 84 : 46);
  }
}

/// The colour of a grade dot on the grade line.
Color gradeDotColor(BuildContext context, num grade) {
  final t = context.tokens;
  return switch (gradeTone(grade)) {
    GradeTone.good => t.good,
    GradeTone.ok => t.ok,
    GradeTone.warn => t.warn,
    GradeTone.bad => t.bad,
  };
}

/// A status in words with a dot before it.
class StatusLabel extends StatelessWidget {
  const StatusLabel(this.text, {super.key, required this.color, this.dot});

  final String text;
  final Color color;

  /// The dot's colour when it differs from the text's.
  final Color? dot;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 7, height: 7, decoration: BoxDecoration(color: dot ?? color, shape: BoxShape.circle)),
          const SizedBox(width: 6),
          Flexible(child: Text(text, style: context.theme.typography.body.xs.copyWith(color: color, fontWeight: FontWeight.w500))),
        ],
      );
}

/// The day of the week over the day of the month, as on a calendar page.
class DateTile extends StatelessWidget {
  const DateTile({super.key, required this.weekday, required this.day});

  final String weekday;
  final int day;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(color: colors.muted, borderRadius: BorderRadius.circular(SchulyRadii.base)),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(weekday.toUpperCase(), style: typography.body.xs2.copyWith(fontSize: 10, height: 1.1, color: colors.mutedForeground, letterSpacing: 0.4)),
          Text('$day', style: typography.body.sm.copyWith(fontSize: 17, height: 1.1, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

/// A segmented control whose thumb slides to the chosen segment.
class Segmented<T> extends StatelessWidget {
  const Segmented({super.key, required this.segments, required this.value, required this.onChange, this.width, this.position});

  final List<(T, String)> segments;
  final T value;
  final ValueChanged<T> onChange;

  /// The control's width; null fills the row.
  final double? width;

  /// Where the pages this control switches stand, in segments, so the thumb moves with the finger.
  final ValueListenable<double>? position;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final index = segments.indexWhere((s) => s.$1 == value).clamp(0, segments.length - 1);
    final dark = colors.brightness == Brightness.dark;
    Alignment thumbAt(double at) => Alignment(segments.length < 2 ? 0 : at / (segments.length - 1) * 2 - 1, 0);
    final thumb = FractionallySizedBox(
      widthFactor: 1 / segments.length,
      heightFactor: 1,
      child: DecoratedBox(decoration: BoxDecoration(color: dark ? const Color(0xFF353941) : const Color(0xFFFFFFFF), borderRadius: BorderRadius.circular(17))),
    );
    return Container(
      width: width,
      height: 40,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: colors.muted, borderRadius: BorderRadius.circular(20)),
      child: Stack(
        children: [
          Positioned.fill(
            child: position == null
                ? AnimatedAlign(duration: Motion.of(context, Motion.base), curve: Motion.ease, alignment: thumbAt(index.toDouble()), child: thumb)
                : ValueListenableBuilder(valueListenable: position!, builder: (context, at, child) => Align(alignment: thumbAt(at), child: child), child: thumb),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, (v, label)) in segments.indexed)
                Expanded(
                  child: FTappable(
                    selected: i == index,
                    onPress: () {
                      if (i == index) return;
                      HapticFeedback.selectionClick();
                      onChange(v);
                    },
                    child: ColoredBox(
                      color: const Color(0x00000000),
                      child: Center(
                        // One line always: a label that would wrap ("Verspätungen" in a third of a phone) shrinks a little instead.
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: AnimatedDefaultTextStyle(
                              duration: Motion.of(context, Motion.fast),
                              style: typography.body.xs.copyWith(fontWeight: FontWeight.w500, color: i == index ? colors.foreground : colors.mutedForeground),
                              child: Text(label, maxLines: 1, softWrap: false),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A round picture with an initial when there is none, and an optional ring.
class Avatar extends StatelessWidget {
  const Avatar({super.key, required this.url, required this.name, required this.size, this.ring});

  final String? url;
  final String? name;
  final double size;
  final Color? ring;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final initial = (name?.trim().isNotEmpty ?? false) ? name!.trim().characters.first.toUpperCase() : '?';
    final fallback = Text(initial, style: TextStyle(color: colors.mutedForeground, fontWeight: FontWeight.w600, fontSize: size * 0.4));
    final avatar = (url == null || url!.isEmpty) ? FAvatar.raw(size: size, child: fallback) : FAvatar(size: size, image: AuthImage(url!), fallback: fallback);
    if (ring == null) return avatar;
    return Container(padding: const EdgeInsets.all(1.5), decoration: BoxDecoration(shape: BoxShape.circle, color: ring), child: avatar);
  }
}

/// A label and a value in a tile, as in the contact details.
FTile keyValueTile(BuildContext context, String label, String value) {
  final typography = context.theme.typography;
  return FTile.raw(
    child: Row(
      children: [
        SizedBox(width: 96, child: Text(label, style: typography.body.xs.copyWith(color: context.theme.colors.mutedForeground))),
        const SizedBox(width: 12),
        Expanded(child: Text(value, style: typography.body.sm)),
      ],
    ),
  );
}

/// A short centred note for empty states.
class EmptyNote extends StatelessWidget {
  const EmptyNote(this.title, {super.key, this.detail});

  final String title;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final typography = context.theme.typography;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 4),
      child: Column(
        children: [
          Text(title, textAlign: TextAlign.center, style: typography.body.sm.copyWith(fontWeight: FontWeight.w500)),
          if (detail != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(detail!, textAlign: TextAlign.center, style: typography.body.sm.copyWith(color: context.theme.colors.mutedForeground))),
        ],
      ),
    );
  }
}

/// Asks before something that can't be taken back. True when confirmed.
Future<bool> confirmSheet(BuildContext context, {required String title, required String body, required String cancel, required String confirm}) async =>
    await showSchulySheet<bool>(
      context,
      builder: (ctx) => SchulySheet(
        title: title,
        body: Text(body, style: ctx.theme.typography.body.sm.copyWith(color: ctx.theme.colors.mutedForeground)),
        footer: SheetButtons(
          left: FButton(variant: .outline, size: .lg, onPress: () => Navigator.of(ctx).pop(false), child: Text(cancel)),
          right: FButton(variant: .destructive, size: .lg, onPress: () => Navigator.of(ctx).pop(true), child: Text(confirm)),
        ),
      ),
    ) ??
    false;

/// The empty state for a section the school's system does not offer at all (see `SchoolDataService.notOffered`).
class NotOfferedNote extends StatelessWidget {
  const NotOfferedNote(this.detail, {super.key});

  final String detail;

  @override
  Widget build(BuildContext context) => EmptyNote(AppLocalizations.of(context)!.notOffered, detail: detail);
}

/// A note block without an icon: Forui's [FAlert], with a red title for a warning.
class Callout extends StatelessWidget {
  const Callout({super.key, required this.title, this.text, this.bad = false});

  final String title;
  final String? text;
  final bool bad;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    return FAlert(
      icon: const SizedBox.shrink(),
      title: Text(title),
      subtitle: text == null ? null : Text(text!),
      style: .delta(
        decoration: .value(BoxDecoration(color: colors.muted, borderRadius: BorderRadius.circular(16))),
        iconStyle: const .delta(size: 0),
        titleTextStyle: .value(typography.body.xs.copyWith(fontWeight: FontWeight.w500, color: bad ? t.bad : colors.foreground)),
        subtitleTextStyle: .value(typography.body.xs.copyWith(color: colors.mutedForeground)),
        padding: const .value(EdgeInsets.fromLTRB(6, 12, 14, 12)),
      ),
    );
  }
}

/// A pushed page: a top bar with a round way back and an optional action, and the headline and content scrolling under it.
class SubPage extends StatelessWidget {
  const SubPage({super.key, required this.backLabel, required this.title, this.action, required this.children, this.onRefresh});

  /// Where back leads, for screen readers.
  final String backLabel;
  final String title;
  final Widget? action;
  final List<Widget> children;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final top = media.padding.top;
    return FScaffold(
      childPad: false,
      child: Stack(
        children: [
          Positioned.fill(
            child: MediaQuery(
              data: media.copyWith(padding: media.padding.copyWith(top: top + kTopBar)),
              child: PageList(onRefresh: onRefresh ?? () async {}, bottom: 24, children: [
                PageTitle(title),
                for (final (i, child) in children.indexed) RiseIn(order: i, child: child),
              ]),
            ),
          ),
          Positioned(top: top + 8, left: kGutter, child: BarButton(icon: FLucideIcons.arrowLeft, semanticsLabel: backLabel, onPress: () => Navigator.of(context).maybePop())),
          if (action != null) Positioned(top: top + 9, right: kGutter, child: action!),
        ],
      ),
    );
  }
}
