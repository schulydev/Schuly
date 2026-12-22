import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';
import 'package:schuly_api/schuly_api.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../domain/grade_report.dart';
import '../../l10n/app_localizations.dart';
import '../../services/privacy_notice_service.dart';

import '../../config/backend_config.dart';
import '../core/theme/schuly_theme.dart';
import '../core/ui/motion.dart';
import '../grades/grade_chart.dart';
import '../timetable/day_timeline.dart';

/// First-run onboarding: three intro slides, then the Account-vs-Private mode
/// choice. The server (hosted vs self-hosted) is an "Advanced" option on that
/// last page, collapsed by default. Forui has no carousel widget, so the swipe is
/// a plain [PageView]; everything else is Forui.
///
/// All selection state lives here so a single bottom "Next" button drives every
/// page: intro -> next, mode -> check the server if one was chosen, then commit.
class OnboardingScreen extends StatefulWidget {
  final Future<void> Function() onChooseAccount;
  final Future<void> Function() onChoosePrivate;

  const OnboardingScreen({
    super.key,
    required this.onChooseAccount,
    required this.onChoosePrivate,
  });

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

enum _Server { hosted, custom }

enum _Mode { account, private }

class _OnboardingScreenState extends State<OnboardingScreen> {
  static const _pageCount = 4;
  static const _modePage = 3;

  final _controller = PageController();
  final _urlCtrl = TextEditingController();
  int _page = 0;

  bool _advancedOpen = false;
  _Server _server = _Server.hosted;
  String? _serverError;
  String? _serverOk;
  bool _probing = false;

  _Mode _mode = _Mode.account;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    // Editing the URL invalidates a prior probe, so re-lock until re-verified.
    _urlCtrl.addListener(() {
      if (_serverOk != null || _serverError != null) {
        setState(() {
          _serverOk = null;
          _serverError = null;
        });
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _urlCtrl.dispose();
    super.dispose();
  }

  void _next() => _controller.nextPage(
        duration: const Duration(milliseconds: 480),
        curve: Motion.ease,
      );

  /// Applies the server chosen under Advanced. Without opening it the server stays as it is. False when the address is not usable.
  Future<bool> _applyServer() async {
    if (!_advancedOpen) return true;
    final t = AppLocalizations.of(context)!;
    if (_server == _Server.hosted) {
      await BackendConfig.setUrl(null);
      return true;
    }
    final raw = _urlCtrl.text.trim();
    if (!BackendConfig.isValidUrl(raw)) {
      setState(() {
        _serverError = t.serverInvalidUrlExample;
        _serverOk = null;
      });
      return false;
    }
    if (BackendConfig.isInsecure(raw)) {
      setState(() {
        _serverError = null;
        _serverOk = null;
      });
      return false;
    }
    setState(() {
      _probing = true;
      _serverError = null;
      _serverOk = null;
    });
    final version = await BackendConfig.probe(raw);
    if (!mounted) return false;
    if (version == null) {
      setState(() {
        _probing = false;
        _serverError = t.serverUnreachableCheck;
      });
      return false;
    }
    await BackendConfig.setUrl(raw);
    if (!mounted) return false;
    setState(() {
      _probing = false;
      _serverOk = t.onbServerConnected(version);
    });
    await Future<void>.delayed(const Duration(milliseconds: 600));
    return mounted;
  }

  Future<void> _commitMode() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (!await _applyServer()) return;
      await (_mode == _Mode.account ? widget.onChooseAccount() : widget.onChoosePrivate());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String get _buttonLabel {
    final t = AppLocalizations.of(context)!;
    if (_probing) return t.serverChecking;
    if (_page == _modePage && _busy) return t.onbPleaseWait;
    return t.onbNext;
  }

  VoidCallback? get _buttonAction {
    if (_probing || _busy) return null;
    if (_page == _modePage) return _commitMode;
    return _next;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final t = AppLocalizations.of(context)!;

    return FScaffold(
      child: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 24),
            Expanded(
              child: PageView(
                controller: _controller,
                onPageChanged: (i) => setState(() => _page = i),
                children: [
                  _IntroPage(
                    visual: ClipRRect(borderRadius: BorderRadius.circular(26), child: Image.asset('assets/app_icon.png', width: 112, height: 112)),
                    title: t.onbWelcomeTitle,
                    body: t.onbWelcomeBody,
                  ),
                  _IntroPage(
                    visual: const _SampleDay(),
                    title: t.onbGlanceTitle,
                    body: t.onbGlanceBody,
                  ),
                  _IntroPage(
                    visual: const _SampleGrades(),
                    title: t.onbProgressTitle,
                    body: t.onbProgressBody,
                  ),
                  _ModeChoicePage(
                    selected: _mode,
                    onSelect: (m) => setState(() => _mode = m),
                    advancedOpen: _advancedOpen,
                    onToggleAdvanced: () => setState(() => _advancedOpen = !_advancedOpen),
                    server: _server,
                    urlController: _urlCtrl,
                    serverError: _serverError,
                    serverOk: _serverOk,
                    onSelectServer: (s) => setState(() {
                      _server = s;
                      _serverError = null;
                      _serverOk = null;
                    }),
                  ),
                ],
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < _pageCount; i++)
                  AnimatedContainer(
                    duration: Motion.of(context, Motion.base),
                    curve: Motion.ease,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == _page ? 22 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: i == _page ? colors.foreground : colors.muted,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
              child: SizedBox(
                width: double.infinity,
                child: FButton(
                  variant: .primary, size: .lg,
                  onPress: _buttonAction,
                  child: Text(_buttonLabel),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _IntroPage extends StatelessWidget {
  final Widget visual;
  final String title;
  final String body;

  const _IntroPage({required this.visual, required this.title, required this.body});

  @override
  Widget build(BuildContext context) {
    final typography = context.theme.typography;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The app itself instead of a drawing of it; a small phone scales it down.
          Expanded(child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: RiseIn(child: ExcludeSemantics(child: IgnorePointer(child: visual)))))),
          const SizedBox(height: 24),
          RiseIn(order: 2, child: Text(title, textAlign: TextAlign.center, style: typography.body.xl2.copyWith(fontWeight: FontWeight.w600, letterSpacing: -1.1))),
          const SizedBox(height: 10),
          RiseIn(order: 3, child: Text(body, textAlign: TextAlign.center, style: typography.body.md.copyWith(color: context.theme.colors.mutedForeground))),
        ],
      ),
    );
  }
}

const double _sampleWidth = 340;

/// A morning on the app's own timeline.
class _SampleDay extends StatelessWidget {
  const _SampleDay();

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    AgendaEntryDto entry(String title, String place, int hour, int minute, int length, [AgendaEntryType type = AgendaEntryType.lesson]) => AgendaEntryDto((b) => b
      ..title = title
      ..place = place
      ..entryType = type
      ..date = DateTime(2026, 1, 1, hour, minute)
      ..endDate = DateTime(2026, 1, 1, hour, minute + length));
    return SizedBox(
      width: _sampleWidth,
      child: DayTimeline(
        entries: [
          entry(t.onbSampleEnglish, 'B 112', 8, 15, 45),
          entry(t.onbSampleMaths, 'A 103', 9, 20, 90),
          entry(t.onbSampleHistory, 'C 301', 11, 0, 45, AgendaEntryType.test),
        ],
        now: DateTime(2026, 1, 1, 10),
        isToday: true,
        compact: true,
      ),
    );
  }
}

/// Three subjects on the app's own grade chart.
class _SampleGrades extends StatelessWidget {
  const _SampleGrades();

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    SubjectResult subject(String name, List<double> scores) {
      final rows = [for (final s in scores) ExamGrade(exam: ExamDto((b) => b..name = ''..classAverage = 0), subject: name, date: null, score: s, weighting: 1, schoolId: null)];
      final exact = weightedMean(rows)!;
      return SubjectResult(key: name, name: name, grade: halfGrade(exact), marker: null, counted: true, rows: rows)..exact = exact;
    }

    return SizedBox(
      width: _sampleWidth,
      child: GradeChart(
        replay: '',
        onExam: (_) {},
        subjects: [
          subject(t.onbSampleHistory, [3.5, 4, 4.5]),
          subject(t.onbSampleMaths, [4.5, 5, 6]),
          subject(t.onbSampleEnglish, [5, 5.5]),
        ],
      ),
    );
  }
}

class _ModeChoicePage extends StatelessWidget {
  final _Mode selected;
  final ValueChanged<_Mode> onSelect;
  final bool advancedOpen;
  final VoidCallback onToggleAdvanced;
  final _Server server;
  final TextEditingController urlController;
  final String? serverError;
  final String? serverOk;
  final ValueChanged<_Server> onSelectServer;

  const _ModeChoicePage({
    required this.selected,
    required this.onSelect,
    required this.advancedOpen,
    required this.onToggleAdvanced,
    required this.server,
    required this.urlController,
    required this.serverError,
    required this.serverOk,
    required this.onSelectServer,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final t = AppLocalizations.of(context)!;

    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight - 32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                t.onbHowUse,
                textAlign: TextAlign.center,
                style: typography.body.xl2.copyWith(fontWeight: FontWeight.w600, letterSpacing: -1.1),
              ),
              const SizedBox(height: 28),
              _ModeCard(
                icon: FLucideIcons.cloud,
                title: t.onbAccountTitle,
                tag: t.onbRecommended,
                body: t.onbAccountBody,
                selected: selected == _Mode.account,
                onTap: () => onSelect(_Mode.account),
              ),
              const SizedBox(height: 14),
              _ModeCard(
                icon: FLucideIcons.shieldCheck,
                title: t.onbPrivateTitle,
                body: t.onbPrivateBody,
                selected: selected == _Mode.private,
                onTap: () => onSelect(_Mode.private),
              ),
              if (selected == _Mode.account) ...[
                const SizedBox(height: 16),
                Text(
                  AppLocalizations.of(context)!.privacySignUpNotice,
                  textAlign: TextAlign.center,
                  style: typography.body.xs2.copyWith(color: colors.mutedForeground),
                ),
                const SizedBox(height: 4),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => launchUrl(Uri.parse(kPrivacyPolicyUrl), mode: LaunchMode.externalApplication),
                  child: Text(
                    AppLocalizations.of(context)!.privacyPolicyLink,
                    textAlign: TextAlign.center,
                    style: typography.body.xs2.copyWith(color: colors.foreground, decoration: TextDecoration.underline),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Text(
                t.onbSwitchLater,
                textAlign: TextAlign.center,
                style: typography.body.xs2.copyWith(color: colors.mutedForeground),
              ),
              const SizedBox(height: 8),
              Align(
                child: FButton(
                  variant: .ghost,
                  mainAxisSize: MainAxisSize.min,
                  onPress: onToggleAdvanced,
                  suffix: AnimatedRotation(turns: advancedOpen ? 0.5 : 0, duration: Motion.of(context, Motion.base), curve: Motion.ease, child: const Icon(FLucideIcons.chevronDown)),
                  child: Text(t.onbAdvanced),
                ),
              ),
              Unfold(open: advancedOpen, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const SizedBox(height: 8),
                _ModeCard(
                  icon: FLucideIcons.cloud,
                  title: t.serverCloud,
                  body: t.onbCloudBody,
                  selected: server == _Server.hosted,
                  onTap: () => onSelectServer(_Server.hosted),
                ),
                const SizedBox(height: 14),
                _ModeCard(
                  icon: FLucideIcons.server,
                  title: t.serverSelfHosted,
                  body: t.onbSelfHostedBody,
                  selected: server == _Server.custom,
                  onTap: () => onSelectServer(_Server.custom),
                ),
                if (server == _Server.custom) ...[
                  const SizedBox(height: 14),
                  FTextField(
                    control: FTextFieldControl.managed(controller: urlController),
                    label: Text(t.serverUrl),
                    hint: 'https://schuly.example.com',
                    autocorrect: false,
                  ),
                  if (BackendConfig.isInsecure(urlController.text)) ...[
                    const SizedBox(height: 8),
                    Text(t.serverHttps, textAlign: TextAlign.center, style: typography.body.xs2.copyWith(color: colors.destructive)),
                  ],
                ],
                if (serverError != null) ...[
                  const SizedBox(height: 12),
                  Text(serverError!, textAlign: TextAlign.center, style: typography.body.xs.copyWith(color: colors.error)),
                ],
                if (serverOk != null) ...[
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(FLucideIcons.circleCheck, size: 16, color: colors.primary),
                      const SizedBox(width: 6),
                      Text(serverOk!, style: typography.body.xs.copyWith(color: colors.primary)),
                    ],
                  ),
                ],
              ])),
            ],
          ),
        ),
      ),
    );
  }
}

class _ModeCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;
  final String? tag;
  final bool selected;
  final VoidCallback? onTap;

  const _ModeCard({required this.icon, required this.title, required this.body, this.tag, this.selected = false, this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;

    return FTappable(
      onPress: onTap,
      selected: selected,
      child: AnimatedContainer(
        duration: Motion.of(context, Motion.fast),
        padding: const EdgeInsets.fromLTRB(18, 16, 16, 18),
        decoration: BoxDecoration(
          color: context.tokens.card,
          borderRadius: BorderRadius.circular(SchulyRadii.card),
          border: Border.all(color: selected ? colors.foreground : colors.border, width: 1.5),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              spacing: 10,
              children: [
                Icon(icon, size: 20, color: colors.foreground),
                Expanded(child: Text(title, style: typography.body.md.copyWith(fontWeight: FontWeight.w600))),
                if (tag != null) Text(tag!, style: typography.body.xs2.copyWith(color: context.tokens.ink, fontWeight: FontWeight.w500)),
                AnimatedContainer(
                  duration: Motion.of(context, Motion.fast),
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: selected ? colors.primary : null, border: Border.all(color: selected ? colors.primary : context.tokens.input, width: 1.5)),
                  child: selected ? Icon(FLucideIcons.check, size: 13, color: colors.primaryForeground) : null,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(body, style: typography.body.xs.copyWith(color: colors.mutedForeground)),
          ],
        ),
      ),
    );
  }
}
