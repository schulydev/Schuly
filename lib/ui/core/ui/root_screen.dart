import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import '../../../l10n/app_localizations.dart';
import '../../../services/active_account_service.dart';
import '../../../services/app_mode_service.dart';
import '../../../services/auth_service.dart';
import '../../../services/backbone/school_backbone.dart';
import '../../../services/linked_accounts_controller.dart';
import '../../../services/onboarding_service.dart';
import '../../../services/privacy_notice_service.dart';
import '../../../services/private_account_store.dart';
import '../../../services/push_service.dart';
import '../../../services/school_data_service.dart';
import '../../../services/secure_store.dart';
import '../../../services/toast_service.dart';
import '../../../services/widgets/widget_service.dart';
import '../../auth/sign_in_screen.dart';
import '../../linking/add_account_flow.dart';
import 'kit.dart';
import 'motion.dart';
import 'sheet.dart';
import '../../dashboard/dashboard_screen.dart';
import '../../onboarding/onboarding_screen.dart';
import '../../privacy/privacy_notice_screen.dart';
import '../../update/check_for_updates.dart';
import '../../../utils/device_strings.dart';

/// Full sign-out through the current backbone: clears the session, the active school, cached school data, and
/// any on-device private-mode credentials. Private mode drops back to account mode afterwards, unless [switchTo]
/// names the mode to continue in. Shared by the sign-out action, account deletion and the mode switch.
Future<void> signOutAndClear({AppMode? switchTo}) async {
  if (AppModeService.instance.isPrivate) {
    await Backbone.current.signOut();
    await ActiveAccountService.instance.clear();
    LinkedAccountsController.instance.clear();
    await PrivacyNoticeService.clearDeviceRecord();
    await AppModeService.instance.setMode(switchTo ?? AppMode.account);
  } else {
    // Delete the device on the backend before signing out, while the access
    // token is still valid.
    await PushService.instance.onSignOut();
    await Backbone.current.signOut();
    await ActiveAccountService.instance.clear();
    LinkedAccountsController.instance.clear();
    if (switchTo != null) await AppModeService.instance.setMode(switchTo);
  }
  SchoolDataService.instance.clear();
  await SchoolDataService.instance.clearCache();
  await WidgetService.instance.clear();
}

/// Signs out of the current mode and continues in the other one. The settings screen confirms first.
Future<void> switchAppMode() => signOutAndClear(switchTo: AppModeService.instance.isPrivate ? AppMode.account : AppMode.private);

class RootScreen extends StatefulWidget {
  const RootScreen({super.key});

  /// The longest the startup session check may take. After that the app shows
  /// the sign-in screen instead of a spinner, whatever is still pending.
  static Duration bootstrapTimeout = const Duration(seconds: 15);

  /// The longest the privacy notice check may hold the dashboard back. After that the app starts, as a failed check asks nothing.
  static Duration noticeTimeout = const Duration(seconds: 6);

  @override
  State<RootScreen> createState() => _RootScreenState();
}

class _RootScreenState extends State<RootScreen> {
  bool? _ready; // signed in (account) or connected (private)
  bool _onboarded = true; // assume seen until loaded, to avoid a flash
  bool _busy = false;

  /// The privacy notice still to confirm. Checked in the background, so no network call decides whether the app starts.
  PrivacyNoticeInfo? _openNotice;

  /// Shown above the sign-in buttons when startup had to give up on the stored session.
  String? _notice;
  bool _announced = false;

  @override
  void initState() {
    super.initState();
    AuthService.sessionEpoch.addListener(_refresh);
    AppModeService.instance.addListener(_onModeChanged);
    ActiveAccountService.instance.addListener(_onSchoolsChanged);
    OnboardingService.seen().then((seen) {
      if (mounted) setState(() => _onboarded = seen);
    });
    _refresh();
  }

  @override
  void dispose() {
    AuthService.sessionEpoch.removeListener(_refresh);
    AppModeService.instance.removeListener(_onModeChanged);
    ActiveAccountService.instance.removeListener(_onSchoolsChanged);
    super.dispose();
  }

  /// The linked accounts and schools belong to one mode: forget them when the mode changes.
  void _onModeChanged() {
    LinkedAccountsController.instance.clear();
    _refresh();
  }

  /// Private mode: removing the last school connection leaves nothing to show, so back to connecting one.
  Future<void> _onSchoolsChanged() async {
    if (!AppModeService.instance.isPrivate || _ready != true) return;
    if ((await PrivateAccountStore.instance.list()).isEmpty) await _refresh();
  }

  /// Decides between the dashboard and the sign-in screen. Bounded by
  /// [RootScreen.bootstrapTimeout]: a keystore or plugin that never answers
  /// ends on the sign-in screen with a notice, never on an endless spinner.
  Future<void> _refresh() async {
    bool ready;
    try {
      ready = await _resolveSession().timeout(RootScreen.bootstrapTimeout);
    } catch (e) {
      debugPrint('RootScreen: startup session check failed ($e)');
      ready = false;
      SecureStore.wasReset.value = true;
    }
    // The notice is resolved before the dashboard can mount, in both modes, so nothing flashes behind it.
    final open = ready ? await _pendingNotice() : null;
    if (!mounted) return;
    // Say it once: the next sign-out is an ordinary one.
    final lostSession = !ready && SecureStore.wasReset.value;
    SecureStore.wasReset.value = false;
    setState(() {
      _ready = ready;
      _openNotice = open;
      _notice = lostSession ? deviceStrings().toastSessionExpiredBody : null;
    });
    if (!ready) _announced = false;
    // Storing the session and the sign-in screen's return both refresh: announce once per sign-in.
    if (ready && !AppModeService.instance.isPrivate && !_announced) {
      _announced = true;
      unawaited(_announceSignedIn());
    }
  }

  /// Reads only the device: no network call decides whether the app starts.
  Future<bool> _resolveSession() async {
    if (AppModeService.instance.isPrivate) {
      final account = await PrivateAccountStore.instance.load();
      if (account == null) SchoolDataService.instance.clear();
      return account != null;
    }
    // A stored refresh token is a session even while the server is out of
    // reach - the dashboard shows its own offline state, and a session the
    // server ended comes back as a 401 that signs out. Without one, only a
    // still-valid cached access token counts (that lookup needs no network).
    final signedIn = await AuthService.hasSession() || await AuthService.getAccessToken() != null;
    if (!signedIn) {
      await ActiveAccountService.instance.clear();
      SchoolDataService.instance.clear();
    }
    return signedIn;
  }

  /// The notice still to confirm, or null. Bounded by [RootScreen.noticeTimeout] so a slow server cannot keep anyone from their data.
  Future<PrivacyNoticeInfo?> _pendingNotice() async {
    try {
      return await PrivacyNoticeService.instance.pending().timeout(RootScreen.noticeTimeout);
    } catch (e) {
      debugPrint('RootScreen: privacy notice check skipped ($e)');
      return null;
    }
  }

  Future<void> _announceSignedIn() async {
    try {
      final token = await AuthService.getAccessToken();
      if (token == null) return;
      await PushService.instance.onSignedIn();
      await _offerPush();
    } catch (e) {
      debugPrint('RootScreen: push registration skipped ($e)');
    }
  }

  /// Once the first data load is in, offers the one-time "turn on notifications" sheet.
  Future<void> _offerPush() async {
    final data = SchoolDataService.instance;
    if (!data.hasLoaded) {
      final loaded = Completer<void>();
      void listener() {
        if (data.hasLoaded && !loaded.isCompleted) loaded.complete();
      }

      data.addListener(listener);
      try {
        await loaded.future.timeout(const Duration(seconds: 30));
      } on TimeoutException {
        return;
      } finally {
        data.removeListener(listener);
      }
    }
    if (!mounted || !await PushService.instance.claimPrompt() || !mounted) return;
    final navContext = ToastService.navigatorKey.currentContext;
    if (navContext == null || !navContext.mounted) return;
    final t = AppLocalizations.of(navContext)!;
    await showSchulySheet<void>(
      navContext,
      builder: (sheetCtx) => SchulySheet(
        title: t.pushPromptTitle,
        body: Text(t.pushPromptBody),
        footer: SheetButtons(
          left: FButton(variant: .outline, size: .lg, onPress: () => Navigator.of(sheetCtx).pop(), child: Text(t.pushPromptNotNow)),
          right: FButton(
            variant: .primary, size: .lg,
            onPress: () {
              Navigator.of(sheetCtx).pop();
              unawaited(PushService.instance.enable());
            },
            child: Text(t.pushPromptTurnOn),
          ),
        ),
      ),
    );
  }

  Future<void> _signIn({bool register = false}) async {
    setState(() => _busy = true);
    try {
      final signedIn = await Navigator.of(context).push<bool>(SchulyRoute(builder: (_) => SignInScreen(register: register)));
      if (signedIn == true) await _refresh();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _connectPrivate() async {
    final linked = await runAddAccountFlow(context);
    if (linked != null) await _refresh();
  }

  Future<void> _onboardWithAccount() async {
    await OnboardingService.markSeen();
    if (mounted) setState(() => _onboarded = true);
    await AppModeService.instance.setMode(AppMode.account);
    await _signIn(register: true);
  }

  Future<void> _onboardWithPrivate() async {
    await OnboardingService.markSeen();
    if (mounted) setState(() => _onboarded = true);
    await AppModeService.instance.setMode(AppMode.private);
    await _connectPrivate();
  }

  Future<void> _signOut() async {
    await signOutAndClear();
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final ready = _ready;

    if (ready == null) {
      return const FScaffold(child: Center(child: FCircularProgress()));
    }
    if (ready) {
      final notice = _openNotice;
      if (notice != null) {
        return PrivacyNoticeScreen(
          info: notice,
          onAccepted: () => setState(() => _openNotice = null),
          onSignOut: _signOut,
        );
      }
      return DashboardScreen(onSignOut: _signOut);
    }
    if (!_onboarded) {
      return OnboardingScreen(
        onChooseAccount: _onboardWithAccount,
        onChoosePrivate: _onboardWithPrivate,
      );
    }

    final colors = context.theme.colors;
    final isPrivate = AppModeService.instance.isPrivate;

    final muted = context.theme.typography.body.md.copyWith(color: colors.mutedForeground);
    return FScaffold(
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            Expanded(
              child: Center(
                child: RiseIn(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ClipRRect(borderRadius: BorderRadius.circular(22), child: Image.asset('assets/app_icon.png', width: 88, height: 88)),
                      const SizedBox(height: 24),
                      Text(t.appTitle, style: context.theme.typography.body.xl2.copyWith(fontWeight: FontWeight.w600, letterSpacing: -1.1)),
                      const SizedBox(height: 6),
                      if (_notice != null) Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(_notice!, textAlign: TextAlign.center, style: context.theme.typography.body.md)),
                      Text(isPrivate ? t.gatePrivateNote : t.gateSignInNote, textAlign: TextAlign.center, style: muted),
                    ],
                  ),
                ),
              ),
            ),
            if (isPrivate) ...[
              FButton(variant: .primary, size: .lg, onPress: _busy ? null : _connectPrivate, child: Text(t.gateConnectSchool)),
              FButton(variant: .outline, size: .lg, onPress: () => AppModeService.instance.setMode(AppMode.account), child: Text(t.gateUseAccount)),
            ] else ...[
              FButton(variant: .primary, size: .lg, onPress: _busy ? null : _signIn, child: Text(t.signIn)),
              FButton(variant: .outline, size: .lg, onPress: () => AppModeService.instance.setMode(AppMode.private), child: Text(t.gateUsePrivate)),
            ],
            const CheckForUpdatesLink(),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}
