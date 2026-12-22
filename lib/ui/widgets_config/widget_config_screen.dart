import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import '../../l10n/app_localizations.dart';
import '../core/theme/schuly_theme.dart';
import '../core/ui/kit.dart';
import '../core/ui/motion.dart';
import '../core/ui/sheet.dart';
import '../settings/settings_screen.dart' show AccentSwatch, accentName;
import 'widget_config.dart';

/// Sets up one home screen widget: the widget itself over the wallpaper, at the size it has, and below it what can be changed.
class WidgetConfigScreen extends StatefulWidget {
  const WidgetConfigScreen({super.key, required this.channel});

  final WidgetConfigChannel channel;

  @override
  State<WidgetConfigScreen> createState() => _WidgetConfigScreenState();
}

class _WidgetConfigScreenState extends State<WidgetConfigScreen> {
  WidgetSetup? _setup;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    widget.channel.load().then((s) => mounted ? setState(() => _setup = s) : null);
  }

  void _change(Map<String, Object?> change) => setState(() => _setup = _setup!.copyWith(change));

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    await widget.channel.save(_setup!.config);
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final media = MediaQuery.of(context);
    final colors = context.theme.colors;
    final setup = _setup;
    return Column(
      children: [
        Expanded(
          child: Padding(
            padding: EdgeInsets.fromLTRB(kGutter, media.padding.top + 8, kGutter, 18),
            child: Column(
              spacing: 14,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    BarButton(icon: FLucideIcons.x, semanticsLabel: t.cancel, onPress: widget.channel.cancel),
                    BarButton(label: t.done, filled: true, onPress: setup == null || _saving ? null : _save),
                  ],
                ),
                Expanded(child: setup == null ? const SizedBox.expand() : Center(child: WidgetPicture(channel: widget.channel, config: setup.config, size: setup.size))),
              ],
            ),
          ),
        ),
        Container(
          height: media.size.height * 0.58,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: colors.background,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(SchulyRadii.sheet)),
            border: Border(top: BorderSide(color: context.tokens.input)),
          ),
          child: setup == null
              ? null
              : ListView(
                  padding: EdgeInsets.fromLTRB(0, 20, 0, media.padding.bottom + 24),
                  children: [
                    for (final (i, section) in _sections(t, setup).indexed) RiseIn(order: i, child: section),
                  ],
                ),
        ),
      ],
    );
  }

  List<Widget> _sections(AppLocalizations t, WidgetSetup s) {
    Widget padded(Widget child) => Padding(padding: const EdgeInsets.symmetric(horizontal: kGutter), child: child);
    final switches = widgetSwitches(t, s);
    final grades = s.family == 'grades';
    final rows = <FTileMixin>[
      if (grades && s.view == 'subject')
        FTile(title: Text(t.widgetOptionSubject), details: Text(s.config['subject'] as String? ?? s.subjects.firstOrNull ?? ''), suffix: const Icon(FLucideIcons.chevronRight), onPress: s.subjects.isEmpty ? null : () => _pickSubject(t)),
      if (grades && (s.view == 'subjects' || s.view == 'auto'))
        FTile(title: Text(t.widgetViewSubjects), details: Text(s.list('subjects').isEmpty ? t.widgetOptionAllSubjects : '${s.list('subjects').length}'), suffix: const Icon(FLucideIcons.chevronRight), onPress: s.subjects.isEmpty ? null : () => _pickSubjects(t)),
      for (final (key, label) in switches) FTile(title: Text(label), suffix: FSwitch(value: s.on(key), onChange: (v) => _change({key: v})), onPress: () => _change({key: !s.on(key)})),
      if (grades && s.view != 'newest') FTile(title: Text(t.widgetOptionDecimals), suffix: FSwitch(value: s.config['decimals'] == 2, onChange: (v) => _change({'decimals': v ? 2 : 1})), onPress: () => _change({'decimals': s.config['decimals'] == 2 ? 1 : 2})),
    ];
    return [
      padded(SectionHead(t.widgetSetupLayout, top: 0)),
      _ViewStrip(channel: widget.channel, setup: s, onPick: (v) => _change({'view': v})),
      if (s.family == 'actions') ...[
        padded(SectionHead(t.widgetActions, top: 26)),
        padded(_ActionList(setup: s, onChange: (a) => _change({'actions': a}))),
      ],
      if (rows.isNotEmpty) ...[
        padded(SectionHead(t.widgetSetupContent, top: 26)),
        padded(FTileGroup(divider: FItemDivider.full, children: rows)),
      ],
      padded(SectionHead(t.widgetSetupLook, top: 26)),
      padded(_Look(setup: s, onChange: _change)),
    ];
  }

  Future<void> _pickSubject(AppLocalizations t) async {
    final s = _setup!;
    final current = s.config['subject'] as String? ?? s.subjects.first;
    final picked = await showSchulySheet<String>(
      context,
      builder: (ctx) => SchulySheet(
        title: t.widgetOptionSubject,
        body: FTileGroup(
          divider: FItemDivider.full,
          children: [for (final name in s.subjects) FTile(title: Text(name), suffix: _Check(name == current), onPress: () => Navigator.of(ctx).pop(name))],
        ),
      ),
    );
    if (picked != null) _change({'subject': picked});
  }

  Future<void> _pickSubjects(AppLocalizations t) => showSchulySheet<void>(
        context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setSheet) {
            final chosen = _setup!.list('subjects');
            void set(List<String> names) {
              // All of them is the same as no choice, so a new subject joins by itself.
              _change({'subjects': names.length == _setup!.subjects.length ? const <String>[] : names});
              setSheet(() {});
            }

            return SchulySheet(
              title: t.widgetViewSubjects,
              action: t.done,
              body: FTileGroup(
                divider: FItemDivider.full,
                children: [
                  FTile(title: Text(t.widgetOptionAllSubjects), suffix: _Check(chosen.isEmpty), onPress: () => set(const [])),
                  for (final name in _setup!.subjects)
                    FTile(title: Text(name), suffix: _Check(chosen.contains(name)), onPress: () => set(chosen.contains(name) ? ([...chosen]..remove(name)) : [...chosen, name])),
                ],
              ),
            );
          },
        ),
      );
}

class _Check extends StatelessWidget {
  const _Check(this.on);

  final bool on;

  @override
  Widget build(BuildContext context) => Icon(FLucideIcons.check, size: 18, color: on ? context.tokens.ink : const Color(0x00000000));
}

/// The widget as it will be placed, no larger than the room there is. A change fades in over what was there.
class WidgetPicture extends StatefulWidget {
  const WidgetPicture({super.key, required this.channel, required this.config, required this.size, this.scale = 1});

  final WidgetConfigChannel channel;
  final Map<String, Object?> config;
  final Size size;
  final double scale;

  @override
  State<WidgetPicture> createState() => _WidgetPictureState();
}

class _WidgetPictureState extends State<WidgetPicture> {
  ui.Image? _image;
  String? _wanted;
  bool _busy = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _draw();
  }

  @override
  void didUpdateWidget(WidgetPicture old) {
    super.didUpdateWidget(old);
    _draw();
  }

  /// One drawing at a time; while one runs, only the newest wish is kept, so dragging the slider never queues up.
  Future<void> _draw() async {
    final night = MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    final wanted = '$night${widget.size}${jsonEncode(widget.config)}';
    if (wanted == _wanted) return;
    _wanted = wanted;
    if (_busy) return;
    _busy = true;
    try {
      final image = await widget.channel.render(widget.config, widget.size, night: night, scale: widget.scale);
      if (mounted) setState(() => _image = image);
    } on PlatformException catch (e) {
      debugPrint('Widget settings: not drawn ($e)');
    } finally {
      _busy = false;
    }
    if (mounted && _wanted != wanted) {
      _wanted = null;
      unawaited(_draw());
    }
  }

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: BoxConstraints.loose(widget.size),
        child: AspectRatio(
          aspectRatio: widget.size.aspectRatio,
          child: AnimatedSwitcher(
            duration: Motion.of(context, Motion.fast),
            layoutBuilder: (current, previous) => Stack(fit: StackFit.expand, children: [...previous, ?current]),
            child: _image == null ? const SizedBox.expand() : RawImage(key: ObjectKey(_image), image: _image, fit: BoxFit.contain, filterQuality: FilterQuality.medium),
          ),
        ),
      );
}

/// Every view as a small picture of this very widget.
class _ViewStrip extends StatefulWidget {
  const _ViewStrip({required this.channel, required this.setup, required this.onPick});

  final WidgetConfigChannel channel;
  final WidgetSetup setup;
  final ValueChanged<String> onPick;

  @override
  State<_ViewStrip> createState() => _ViewStripState();
}

class _ViewStripState extends State<_ViewStrip> {
  // All thumbnails share one scale, the widget's own shape, within a box that leaves the next one peeking in.
  late final double fit = math.min(math.min(132 / widget.setup.size.width, 104 / widget.setup.size.height), 1.0);
  late final Size box = widget.setup.size * fit;
  late final double _tile = math.max(box.width, 72) + 16;
  late final ScrollController _scroll = ScrollController(
    initialScrollOffset: _tile * math.max(0, widgetViews(AppLocalizations.of(context)!, widget.setup.family).indexWhere((v) => v.$1 == widget.setup.view) - 1),
  );

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final colors = context.theme.colors;
    final setup = widget.setup;
    final channel = widget.channel;
    final views = widgetViews(t, setup.family);
    return SizedBox(
      height: box.height + 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        // Opens with the chosen view in sight.
        controller: _scroll,
        padding: const EdgeInsets.symmetric(horizontal: kGutter),
        itemCount: views.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, i) {
          final (view, label) = views[i];
          final on = view == setup.view;
          return FTappable(
            selected: on,
            semanticsLabel: label,
            onPress: () {
              if (on) return;
              HapticFeedback.selectionClick();
              widget.onPick(view);
            },
            child: SizedBox(
              width: _tile,
              child: Column(
                spacing: 8,
                children: [
                  AnimatedContainer(
                    duration: Motion.of(context, Motion.fast),
                    height: box.height + 16,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: colors.muted,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: on ? context.tokens.ink : const Color(0x00000000), width: 2),
                    ),
                    child: SizedBox.fromSize(size: box, child: WidgetPicture(channel: channel, config: {...setup.config, 'view': view}, size: setup.size, scale: math.min(1, fit * 1.15))),
                  ),
                  Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.theme.typography.body.xs.copyWith(fontWeight: FontWeight.w500, color: on ? colors.foreground : colors.mutedForeground)),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// The chosen actions, in the order they stand in the widget: dragged by the handle, taken out, and added from what is left.
class _ActionList extends StatelessWidget {
  const _ActionList({required this.setup, required this.onChange});

  final WidgetSetup setup;
  final ValueChanged<List<String>> onChange;

  static const _row = 52.0;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final colors = context.theme.colors;
    final style = context.theme.typography.body.sm.copyWith(fontWeight: FontWeight.w500);
    final chosen = [for (final a in setup.list('actions')) if (setup.actions.contains(a)) a];
    final left = [for (final a in setup.actions) if (!chosen.contains(a)) a];
    Widget round(IconData icon, String label, VoidCallback? onPress) => FTappable(
          onPress: onPress,
          semanticsLabel: label,
          child: SizedBox(width: 44, height: _row, child: Icon(icon, size: 18, color: colors.mutedForeground.withValues(alpha: onPress == null ? 0.35 : 1))),
        );
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: context.tokens.card, border: Border.all(color: colors.border), borderRadius: BorderRadius.circular(SchulyRadii.list)),
      child: Column(
        children: [
          ReorderableList(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: chosen.length,
            onReorderItem: (from, to) {
              final next = [...chosen];
              next.insert(to, next.removeAt(from));
              onChange(next);
            },
            proxyDecorator: (child, _, _) => DecoratedBox(decoration: BoxDecoration(color: colors.muted, borderRadius: BorderRadius.circular(14)), child: child),
            itemBuilder: (context, i) => SizedBox(
              key: ValueKey(chosen[i]),
              height: _row,
              child: Row(
                children: [
                  ReorderableDragStartListener(index: i, child: Semantics(label: t.widgetActionMove, child: Container(width: 46, height: _row, color: const Color(0x00000000), child: Icon(FLucideIcons.gripVertical, size: 18, color: colors.mutedForeground)))),
                  Expanded(child: Text(widgetActionName(t, chosen[i]), maxLines: 1, overflow: TextOverflow.ellipsis, style: style)),
                  round(FLucideIcons.x, t.widgetActionRemove, chosen.length == 1 ? null : () => onChange([...chosen]..removeAt(i))),
                ],
              ),
            ),
          ),
          for (final a in left)
            FTappable(
              onPress: () => onChange([...chosen, a]),
              semanticsLabel: '${t.widgetActionAdd}: ${widgetActionName(t, a)}',
              child: Container(
                height: _row,
                decoration: BoxDecoration(border: Border(top: BorderSide(color: colors.border))),
                child: Row(
                  children: [
                    const SizedBox(width: 46),
                    Expanded(child: Text(widgetActionName(t, a), maxLines: 1, overflow: TextOverflow.ellipsis, style: style.copyWith(color: colors.mutedForeground))),
                    SizedBox(width: 44, child: Icon(FLucideIcons.plus, size: 18, color: colors.foreground)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Theme, colour and how much of the wallpaper shows through.
class _Look extends StatelessWidget {
  const _Look({required this.setup, required this.onChange});

  final WidgetSetup setup;
  final ValueChanged<Map<String, Object?>> onChange;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final colors = context.theme.colors;
    final text = context.theme.typography.body.sm.copyWith(fontWeight: FontWeight.w500);
    final accent = setup.config['accent'] as String?;
    final own = AppAccent.presets.where((a) => a.name == accent).firstOrNull;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
      decoration: BoxDecoration(color: context.tokens.card, border: Border.all(color: colors.border), borderRadius: BorderRadius.circular(SchulyRadii.card)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Segmented<String>(
            value: setup.config['theme']! as String,
            onChange: (v) => onChange({'theme': v}),
            segments: [('system', t.settingsThemeSystem), ('light', t.settingsThemeLight), ('dark', t.settingsThemeDark)],
          ),
          const SizedBox(height: 10),
          Segmented<String>(
            value: setup.config['fill']! as String,
            onChange: (v) => onChange({'fill': v}),
            segments: [('card', t.widgetLookNeutral), ('accent', t.widgetLookFilled)],
          ),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(t.widgetLookColor, style: text),
              Text(own == null ? t.widgetLookAppAccent : accentName(t, own), style: text.copyWith(color: colors.mutedForeground, fontWeight: FontWeight.w400)),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: FTappable(
                  onPress: () => onChange({'accent': null, 'accentLight': null, 'accentDark': null}),
                  selected: own == null,
                  semanticsLabel: t.widgetLookAppAccent,
                  child: SizedBox(
                    width: 40,
                    height: 44,
                    child: Center(
                      child: Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: own == null ? context.tokens.ink : context.tokens.input, width: own == null ? 2 : 1)),
                        child: Icon(FLucideIcons.smartphone, size: 15, color: own == null ? colors.foreground : colors.mutedForeground),
                      ),
                    ),
                  ),
                ),
              ),
              for (final a in AppAccent.presets)
                Expanded(child: AccentSwatch(
                  accent: a,
                  brightness: colors.brightness,
                  selected: a == own,
                  label: accentName(t, a),
                  onPress: () => onChange({'accent': a.name, 'accentLight': a.colors(Brightness.light).ink.toARGB32(), 'accentDark': a.colors(Brightness.dark).ink.toARGB32()}),
                )),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(t.widgetLookBackground, style: text),
              Text('${setup.config['opacity']} %', style: text.copyWith(color: colors.mutedForeground, fontWeight: FontWeight.w400, fontFeatures: const [FontFeature.tabularFigures()])),
            ],
          ),
          const SizedBox(height: 6),
          FSlider(
            control: .managedContinuous(
              initial: FSliderValue(max: (setup.config['opacity']! as num) / 100),
              onChange: (v) => onChange({'opacity': (v.max * 20).round() * 5}),
            ),
          ),
        ],
      ),
    );
  }
}
