import '../core/ui/auth_image.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show Factory;
import 'package:flutter/gestures.dart' show EagerGestureRecognizer, OneSequenceGestureRecognizer;
import 'package:flutter/services.dart' show SystemChrome, SystemUiMode;
import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';
import 'package:schuly_api/schuly_api.dart';
import 'package:screen_brightness/screen_brightness.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../l10n/app_localizations.dart';
import '../../services/active_account_service.dart';
import '../../services/backbone/remote_target.dart';
import '../../services/student_id_card_service.dart';
import '../core/dates.dart';
import '../core/theme/schuly_theme.dart';
import '../core/ui/kit.dart';
import '../core/ui/motion.dart';

/// What the Lernendenausweis shows. Filled from the school profile; programme, validity and the student number come
/// once the school connection provides them (after mydrift's `StudentIdCard.fromProfile`).
class StudentId {
  const StudentId({
    required this.firstName,
    required this.lastName,
    required this.schoolName,
    this.email,
    this.since,
    this.photoUrl,
  });

  factory StudentId.fromProfile(
    SchoolUserDto me, {
    String? schoolName,
    String? photoUrl,
  }) => StudentId(
    firstName: me.firstName,
    lastName: me.lastName,
    schoolName: schoolName ?? me.schoolName ?? '',
    email: me.email.isEmpty ? null : me.email,
    since: me.entryDate == null
        ? null
        : DateTime(me.entryDate!.year, me.entryDate!.month, me.entryDate!.day),
    photoUrl: photoUrl,
  );

  final String firstName;
  final String lastName;
  final String schoolName;
  final String? email;
  final DateTime? since;
  final String? photoUrl;

  String get fullName => '$firstName $lastName'.trim();
}

/// Opens the Lernendenausweis. [fallback] is the self-built card, shown only when the school does not offer the official
/// one. With [from], the place of the card on the screen it is opened from, the page grows out of it.
Future<void> openStudentId(BuildContext context, StudentId? fallback, {Rect? from}) {
  final page = StudentIdPage(fallback: fallback);
  return Navigator.of(context).push(from == null ? SchulyRoute<void>(builder: (_) => page) : _CardRoute(from: from, child: page));
}

/// Lifts the card out of the page below: its outline grows to the whole screen while the card's surface turns into the
/// page. The page keeps its final size all the way, so nothing in it moves or wraps.
class _CardRoute extends PageRouteBuilder<void> {
  _CardRoute({required Rect from, required Widget child})
      : super(
          opaque: false,
          transitionDuration: const Duration(milliseconds: 460),
          reverseTransitionDuration: const Duration(milliseconds: 340),
          pageBuilder: (_, _, _) => child,
          transitionsBuilder: (context, animation, _, child) {
            if (Motion.reduced(context)) return FadeTransition(opacity: animation, child: child);
            final size = MediaQuery.sizeOf(context);
            return AnimatedBuilder(
              animation: animation,
              child: child,
              builder: (context, child) {
                final t = Motion.ease.transform(animation.value);
                final rect = Rect.lerp(from, Offset.zero & size, t)!;
                return Stack(
                  children: [
                    Positioned.fromRect(
                      rect: rect,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(SchulyRadii.card * (1 - t)),
                        child: ColoredBox(
                          color: context.tokens.idCardTop,
                          child: Opacity(
                            opacity: (t * 1.6 - 0.2).clamp(0.0, 1.0),
                            child: OverflowBox(alignment: Alignment.topCenter, minWidth: size.width, maxWidth: size.width, minHeight: size.height, maxHeight: size.height, child: child),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            );
          },
        );
}

/// Lets go of the card kept ready, when the account is left.
void forgetStudentId() => _LoadedCard.drop();

/// Gets the saved card ready before it is opened, so opening it only has to show it.
Future<void> warmStudentId() async {
  if (WebViewPlatform.instance == null) return;
  try {
    final service = StudentIdCardService.instance;
    final target = await service.resolveTarget(active: ActiveAccountService.instance.active);
    if (target == null) return;
    // Without a saved copy yet, the first one is fetched here, so already the first opening has it.
    _LoadedCard.warm((await service.cached(target) ?? await service.fetch(target)).html);
  } catch (_) {
    // Only a head start: the page loads the card itself.
  }
}

/// Only the card itself may load in the WebView: it comes as an HTML string (about:blank) with `data:` images.
bool studentIdCardAllowsNavigation(String url) {
  final scheme = Uri.tryParse(url)?.scheme.toLowerCase();
  return scheme == 'data' || scheme == 'about';
}

/// Full brightness, no screen lock and no system bars while the card is shown, so a QR reader at the door can scan it;
/// all are put back on exit.
class StudentIdScreen {
  const StudentIdScreen();

  Future<bool> enter() async {
    try {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } catch (_) {}
    var wasAwake = false;
    try {
      wasAwake = await WakelockPlus.enabled;
      await WakelockPlus.enable();
    } catch (_) {}
    try {
      await ScreenBrightness.instance.setApplicationScreenBrightness(1.0);
    } catch (_) {}
    return wasAwake;
  }

  Future<void> leave({required bool wasAwake}) async {
    try {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    } catch (_) {}
    try {
      await ScreenBrightness.instance.resetApplicationScreenBrightness();
    } catch (_) {}
    try {
      if (!wasAwake) await WakelockPlus.disable();
    } catch (_) {}
  }
}

/// The official Lernendenausweis as Schulnetz renders it, unchanged, in a WebView without JavaScript. The saved copy shows
/// at once, on the whole screen, and is refreshed in the background; the refresh button asks Schulnetz again. Only a
/// school that does not offer the card gets the self-built [fallback], marked as not the official one.
class StudentIdPage extends StatefulWidget {
  const StudentIdPage({
    super.key,
    this.fallback,
    this.service,
    this.target,
    this.screen = const StudentIdScreen(),
    this.cardView,
  });

  final StudentId? fallback;
  final StudentIdCardService? service;

  /// Where the card comes from; resolved from the app mode and the active school when not given.
  final RemoteTarget? target;
  final StudentIdScreen screen;

  /// Draws the card HTML; the WebView by default (widget tests have no platform WebView).
  final Widget Function(String html)? cardView;

  @override
  State<StudentIdPage> createState() => _StudentIdPageState();
}

class _StudentIdPageState extends State<StudentIdPage> {
  StudentIdCardService get _service =>
      widget.service ?? StudentIdCardService.instance;

  RemoteTarget? _target;
  StudentIdCard? _card;
  StudentIdCardFailure? _failure;
  bool _loading = true;
  Future<bool>? _entered;
  Animation<double>? _arrival;

  @override
  void initState() {
    super.initState();
    _start();
  }

  // Hiding the system bars changes the page's insets, so that waits until the page has arrived.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_arrival != null || _entered != null) return;
    final animation = ModalRoute.of(context)?.animation;
    if (animation == null || animation.isCompleted) {
      _entered = widget.screen.enter();
    } else {
      _arrival = animation..addStatusListener(_onArrival);
    }
  }

  void _onArrival(AnimationStatus status) {
    if (status == AnimationStatus.completed) _entered ??= widget.screen.enter();
  }

  @override
  void dispose() {
    _arrival?.removeStatusListener(_onArrival);
    _entered?.then((wasAwake) => widget.screen.leave(wasAwake: wasAwake));
    super.dispose();
  }

  Future<void> _start() async {
    final target =
        widget.target ??
        await _service.resolveTarget(active: ActiveAccountService.instance.active);
    if (!mounted) return;
    if (target == null) {
      setState(() {
        _loading = false;
        _failure = StudentIdCardFailure.notOffered;
      });
      return;
    }
    _target = target;
    final cached = await _service.cached(target);
    if (!mounted) return;
    if (cached != null) setState(() => _card = cached);
    await _refresh();
  }

  Future<void> _refresh() async {
    final target = _target;
    if (target == null) return;
    setState(() => _loading = true);
    try {
      final card = await _service.fetch(target);
      if (!mounted) return;
      setState(() {
        _card = card;
        _failure = null;
      });
    } on StudentIdCardException catch (e) {
      if (!mounted) return;
      setState(() {
        _failure = e.kind;
        if (e.kind == StudentIdCardFailure.notOffered) _card = null;
      });
    } catch (_) {
      if (mounted) setState(() => _failure = StudentIdCardFailure.unavailable);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final card = _card;
    // The card's page from the first frame: while it loads, its outline stands where the card will be.
    if (card != null || _failure == null) return _fullscreen(context, card);

    final List<Widget> body;
    if (_failure == StudentIdCardFailure.notOffered) {
      final fallback = widget.fallback;
      body = [
        Callout(
          title: t.studentIdNotOfficialTitle,
          text: t.studentIdNotOfficialBody,
        ),
        const SizedBox(height: 14),
        if (fallback != null)
          _SelfBuiltCard(card: fallback)
        else
          EmptyNote(t.studentIdNotOfficialTitle),
      ];
    } else {
      body = [
        Callout(
          title: _failure == StudentIdCardFailure.signInExpired
              ? t.studentIdSignInExpired
              : t.studentIdUnavailable,
          text: t.studentIdPullToRetry,
          bad: true,
        ),
      ];
    }

    return SubPage(
      backLabel: t.tabAccount,
      title: t.studentIdTitle,
      onRefresh: _refresh,
      children: body,
    );
  }

  /// The official card on the whole screen: no title, only a small close button in the top corner and one line at the
  /// bottom with the date, the refresh and what went wrong. A card taller than the screen scrolls inside the WebView.
  Widget _fullscreen(BuildContext context, StudentIdCard? card) {
    final t = AppLocalizations.of(context)!;
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final dates = Dates(context);
    final padding = MediaQuery.paddingOf(context);
    final failure = switch (_failure) {
      StudentIdCardFailure.signInExpired => t.studentIdSignInExpired,
      StudentIdCardFailure.unavailable => t.studentIdUnavailable,
      _ => null,
    };
    return FScaffold(
      childPad: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: ColoredBox(
                    key: card == null ? null : const ValueKey('student-id-official'),
                    color: const Color(0xFFFFFFFF),
                    child: card != null && widget.cardView != null ? widget.cardView!(card.html) : _OfficialCard(html: card?.html),
                  ),
                ),
                Positioned(
                  top: padding.top + 8,
                  right: padding.right + 8,
                  child: _RoundButton(
                    label: t.close,
                    icon: FLucideIcons.x,
                    onPress: () => Navigator.of(context).maybePop(),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(padding.left + 16, 6, padding.right + 8, padding.bottom + 6),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (failure != null)
                        Text(
                          '$failure. ${t.studentIdSavedCopy}',
                          style: typography.body.xs2.copyWith(color: context.tokens.bad),
                        ),
                      Text(
                        card == null ? '' : t.studentIdAsOf('${dates.full(card.fetchedAt)} ${dates.hm(card.fetchedAt)}'),
                        style: typography.body.xs2.copyWith(color: colors.mutedForeground),
                      ),
                    ],
                  ),
                ),
                SizedBox.square(
                  dimension: 36,
                  child: _loading
                      ? Center(
                          child: SizedBox.square(
                            dimension: 14,
                            child: FCircularProgress(style: const .delta(iconStyle: .delta(size: 14))),
                          ),
                        )
                      : _RoundButton(label: t.studentIdRefresh, icon: FLucideIcons.refreshCw, onPress: _refresh, plain: true),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A small round icon button for the fullscreen card: dark and see-through over the card, or [plain] in the footer.
class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.label, required this.icon, required this.onPress, this.plain = false});

  final String label;
  final IconData icon;
  final VoidCallback onPress;
  final bool plain;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    return Semantics(
      button: true,
      label: label,
      child: FTappable(
        onPress: onPress,
        child: Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: plain ? null : const BoxDecoration(shape: BoxShape.circle, color: Color(0x73000000)),
          child: Icon(icon, size: 18, color: plain ? colors.mutedForeground : const Color(0xFFFFFFFF)),
        ),
      ),
    );
  }
}

/// The card's HTML in a WebView that has it on screen or is getting there: JavaScript off, white background, and no way
/// to navigate anywhere.
class _LoadedCard {
  _LoadedCard(this.html) {
    controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.disabled)
      ..setBackgroundColor(const Color(0xFFFFFFFF))
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) => studentIdCardAllowsNavigation(request.url) ? NavigationDecision.navigate : NavigationDecision.prevent,
          onPageFinished: (_) => _ready.complete(),
        ),
      )
      ..loadHtmlString(html);
  }

  static _LoadedCard? _warm;

  static void warm(String html) {
    if (_warm?.html != html) _warm = _LoadedCard(html);
  }

  /// The card loaded ahead for this very HTML, or a new one.
  static _LoadedCard of(String html) {
    warm(html);
    return _warm!;
  }

  static void drop() => _warm = null;

  final String html;
  late final WebViewController controller;
  final _ready = _Once();
  Future<void> get ready => _ready.future;
}

/// A completer that takes being completed twice, as a page can finish loading more than once.
class _Once {
  final _completer = Completer<void>();
  Future<void> get future => _completer.future;
  void complete() {
    if (!_completer.isCompleted) _completer.complete();
  }
}

/// The official card, with its outline until it is on screen. A fresh copy takes over only once it has loaded, so an open
/// card never blinks.
class _OfficialCard extends StatefulWidget {
  const _OfficialCard({required this.html});

  final String? html;

  @override
  State<_OfficialCard> createState() => _OfficialCardState();
}

class _OfficialCardState extends State<_OfficialCard> {
  _LoadedCard? _shown;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant _OfficialCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.html != widget.html) _load();
  }

  Future<void> _load() async {
    final html = widget.html;
    if (html == null) return;
    final card = _LoadedCard.of(html);
    await card.ready;
    if (mounted && widget.html == html) setState(() => _shown = card);
  }

  @override
  Widget build(BuildContext context) {
    final card = _shown;
    return AnimatedSwitcher(
      duration: Motion.of(context, Motion.base),
      layoutBuilder: (current, previous) => Stack(fit: StackFit.expand, children: [...previous, ?current]),
      child: card == null
          ? const _CardOutline()
          : WebViewWidget(
              key: ObjectKey(card),
              controller: card.controller,
              // Drags on the card scroll the card, not the page, so a card taller than its box can be scrolled to its end.
              gestureRecognizers: {Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new)},
            ),
    );
  }
}

/// Where the picture, the lines and the code of a card will be.
class _CardOutline extends StatelessWidget {
  const _CardOutline();

  @override
  Widget build(BuildContext context) {
    Widget block(double width, double height, [double radius = 6]) => Container(width: width, height: height, decoration: BoxDecoration(color: const Color(0xFFECEEF1), borderRadius: BorderRadius.circular(radius)));
    return Padding(
      padding: EdgeInsets.fromLTRB(28, MediaQuery.paddingOf(context).top + 72, 28, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          block(132, 172, 10),
          const SizedBox(height: 28),
          for (final width in const [90.0, 190.0, 150.0, 210.0]) Padding(padding: const EdgeInsets.only(bottom: 14), child: block(width, 14)),
          const SizedBox(height: 14),
          block(168, 168, 10),
        ],
      ),
    );
  }
}

/// The card Schuly draws itself from the school profile; tap or "Turn over" flips it.
class _SelfBuiltCard extends StatefulWidget {
  const _SelfBuiltCard({required this.card});

  final StudentId card;

  @override
  State<_SelfBuiltCard> createState() => _SelfBuiltCardState();
}

class _SelfBuiltCardState extends State<_SelfBuiltCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _flip = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 600),
  );

  @override
  void dispose() {
    _flip.dispose();
    super.dispose();
  }

  void _turn() =>
      _flip.status == AnimationStatus.completed ||
          _flip.status == AnimationStatus.forward
      ? _flip.reverse()
      : _flip.forward();

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    return Column(
      key: const ValueKey('student-id-self-built'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          label: t.studentIdTurn,
          child: GestureDetector(
            onTap: _turn,
            child: AspectRatio(
              aspectRatio: 1.586,
              child: AnimatedBuilder(
                animation: _flip,
                builder: (context, _) {
                  final v = Curves.easeOutCubic.transform(_flip.value);
                  final angle = v * math.pi;
                  final showBack = angle > math.pi / 2;
                  return Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.identity()
                      ..setEntry(3, 2, 0.0008)
                      ..rotateY(angle),
                    child: showBack
                        ? Transform(
                            alignment: Alignment.center,
                            transform: Matrix4.rotationY(math.pi),
                            child: _Back(card: widget.card),
                          )
                        : _Front(card: widget.card),
                  );
                },
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        FButton(
          variant: .outline, size: .lg,
          prefix: const Icon(FLucideIcons.rotateCcw),
          onPress: _turn,
          child: Text(t.studentIdTurn),
        ),
      ],
    );
  }
}

/// The top of the self-built card, looking out of the account page like a card out of a wallet. A tap opens the
/// Lernendenausweis.
class StudentIdPeek extends StatelessWidget {
  const StudentIdPeek({super.key, required this.card, required this.onPress});

  final StudentId? card;

  /// Gets the card's place on the screen, for the page to grow out of.
  final ValueChanged<Rect> onPress;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final card = this.card;
    return FTappable(
      onPress: () {
        final box = context.findRenderObject()! as RenderBox;
        onPress(box.localToGlobal(Offset.zero) & box.size);
      },
      semanticsLabel: t.studentIdTitle,
      child: ClipRect(
        child: ShaderMask(
        shaderCallback: (rect) => const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, stops: [0.62, 1], colors: [Color(0xFFFFFFFF), Color(0x00FFFFFF)]).createShader(rect),
        blendMode: BlendMode.dstIn,
        child: SizedBox(
          height: 112,
          child: OverflowBox(
            alignment: Alignment.topCenter,
            maxHeight: 210,
            child: SizedBox(
              height: 210,
              child: _Face(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text(t.studentIdTitle, style: typography.body.xs.copyWith(fontWeight: FontWeight.w500, color: colors.mutedForeground))),
                        Icon(FLucideIcons.maximize2, size: 16, color: colors.mutedForeground),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (card != null) ...[
                      Text(card.fullName, maxLines: 1, overflow: TextOverflow.ellipsis, style: typography.body.lg.copyWith(fontWeight: FontWeight.w600, letterSpacing: -0.4)),
                      Text(card.schoolName, maxLines: 1, overflow: TextOverflow.ellipsis, style: typography.body.xs.copyWith(color: colors.mutedForeground)),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      ),
    );
  }
}

class _Face extends StatelessWidget {
  const _Face({
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(16, 14, 16, 14),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(SchulyRadii.card),
        border: Border.all(color: tokens.input),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [tokens.idCardTop, tokens.idCardBottom],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -90,
            top: -110,
            child: Container(
              width: 300,
              height: 260,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    tokens.ink.withValues(alpha: 0.16),
                    tokens.ink.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: Padding(padding: padding, child: child),
          ),
        ],
      ),
    );
  }
}

Widget _field(BuildContext context, String label, String? value) {
  final typography = context.theme.typography;
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        label.toUpperCase(),
        style: typography.body.xs2.copyWith(
          fontSize: 9.5,
          letterSpacing: 0.6,
          color: context.theme.colors.mutedForeground,
          height: 1.3,
        ),
      ),
      Text(
        value?.isNotEmpty == true ? value! : '-',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: typography.body.xs.copyWith(
          fontWeight: FontWeight.w600,
          height: 1.25,
        ),
      ),
    ],
  );
}

class _Front extends StatelessWidget {
  const _Front({required this.card});

  final StudentId card;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final now = DateTime.now();
    final startYear = now.month >= 8 ? now.year : now.year - 1;
    return _Face(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  t.studentIdTitle.toUpperCase(),
                  style: typography.body.xs2.copyWith(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.9,
                    color: colors.mutedForeground,
                  ),
                ),
              ),
              Text(
                '$startYear/${(startYear + 1) % 100}',
                style: typography.body.xs2.copyWith(
                  fontSize: 11,
                  color: colors.mutedForeground,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(SchulyRadii.md),
                  child: SizedBox(
                    width: 74,
                    height: 98,
                    child: card.photoUrl?.isNotEmpty == true
                        ? Image(
                            image: AuthImage(card.photoUrl!),
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) =>
                                ColoredBox(color: colors.muted),
                          )
                        : ColoredBox(
                            color: colors.muted,
                            child: Center(
                              child: Text(
                                card.fullName.isEmpty
                                    ? '?'
                                    : card.fullName.characters.first,
                                style: typography.body.xl3.copyWith(
                                  color: colors.mutedForeground,
                                ),
                              ),
                            ),
                          ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 6,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: _field(
                              context,
                              t.studentIdLastName,
                              card.lastName,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _field(
                              context,
                              t.studentIdFirstName,
                              card.firstName,
                            ),
                          ),
                        ],
                      ),
                      _field(context, t.studentIdSchool, card.schoolName),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (card.since != null)
            Text(
              t.studentIdSince(Dates(context).full(card.since!)),
              style: typography.body.xs2.copyWith(
                fontSize: 11,
                color: colors.mutedForeground,
              ),
            ),
        ],
      ),
    );
  }
}

class _Back extends StatelessWidget {
  const _Back({required this.card});

  final StudentId card;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final colors = context.theme.colors;
    return _Face(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 14),
          Container(height: 30, color: const Color(0xFF030303)),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  _field(context, t.studentIdEmail, card.email),
                  Text(
                    t.studentIdBackNote,
                    style: context.theme.typography.body.xs2.copyWith(
                      color: colors.mutedForeground,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
