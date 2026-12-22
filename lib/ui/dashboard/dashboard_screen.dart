import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import '../../config/backend_config.dart';
import '../../services/active_account_service.dart';
import '../../services/api_client.dart';
import '../../services/backbone/school_backbone.dart';
import '../../services/profile_refresh_requests.dart';
import '../../services/school_data_service.dart';
import '../absences/absences_page.dart';
import '../documents/documents_page.dart';
import '../core/ui/load_state.dart';
import '../account/account_page.dart';
import '../grades/grades_page.dart';
import '../home/home_page.dart';
import '../timetable/timetable_page.dart';
import '../../services/widgets/widget_links.dart';
import '../account/student_id_page.dart';
import '../authenticator/authenticator_vault_screen.dart';
import 'tab_requests.dart';
import '../../l10n/app_localizations.dart';
import '../../services/reported_absences.dart';
import '../core/ui/kit.dart';
import 'dashboard_scope.dart';
import 'nav_bar.dart';
import '../linking/add_account_flow.dart';
import '../linking/reauth_banner.dart';
import '../linking/schools_accounts_screen.dart';
import '../../services/linked_accounts_controller.dart';

class DashboardScreen extends StatefulWidget {
  final VoidCallback onSignOut;
  const DashboardScreen({super.key, required this.onSignOut});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> with WidgetsBindingObserver {
  String? _pictureUrl;
  String? _userName;
  String? _userEmail;
  String? _privateTitle;
  int _index = 0;
  DateTime? _lastClaimsRead;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ActiveAccountService.instance.addListener(_onActiveChanged);
    TabRequests.pending.addListener(_onTabRequested);
    _onTabRequested();
    WidgetLinks.instance.pending.addListener(_onWidgetLink);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onWidgetLink());
    ProfileRefreshRequests.pending.addListener(_onProfileRequested);
    ReportedAbsences.instance.start();
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    ActiveAccountService.instance.removeListener(_onActiveChanged);
    TabRequests.pending.removeListener(_onTabRequested);
    WidgetLinks.instance.pending.removeListener(_onWidgetLink);
    ProfileRefreshRequests.pending.removeListener(_onProfileRequested);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    // The school data refreshes on return in both modes once it is old enough.
    unawaited(SchoolDataService.instance.refreshOnResume());
    if (!Backbone.current.can(BackboneCapability.serverAccount)) return;
    final requested = ProfileRefreshRequests.pending.value;
    final stale = _lastClaimsRead == null ||
        DateTime.now().difference(_lastClaimsRead!) > const Duration(seconds: 60);
    if (!requested && !stale) return;
    ProfileRefreshRequests.clear();
    unawaited(_loadProfile());
  }

  /// Reads the signed-in account's name, email and picture; again on resume, so
  /// a picture changed in the web app shows up without an app restart.
  Future<void> _loadProfile() async {
    _lastClaimsRead = DateTime.now();
    try {
      final me = (await ApiClient.instance.api.getAuthApi().apiAuthMeGet()).data;
      if (!mounted || me == null) return;
      setState(() {
        _pictureUrl = BackendConfig.resolveUrl(me.profilePictureUrl);
        _userName = me.displayName;
        _userEmail = me.email.isEmpty ? null : me.email;
      });
    } catch (_) {}
  }

  /// A picture changed in Settings: load the profile now, as the Account tab does.
  void _onProfileRequested() {
    if (!ProfileRefreshRequests.pending.value || !Backbone.current.can(BackboneCapability.serverAccount)) return;
    ProfileRefreshRequests.clear();
    unawaited(_loadProfile());
  }

  void _onTabRequested() {
    final tab = TabRequests.pending.value;
    if (tab == null) return;
    final index = DashboardTab.values.indexOf(tab);
    if (mounted && index != _index) setState(() => _index = index);
    TabRequests.clear();
  }

  /// A tap on a home screen widget. Only a mounted dashboard (signed in) acts on it, so a tap from a signed-out app waits.
  void _onWidgetLink() {
    if (!mounted) return;
    final link = WidgetLinks.instance.take();
    if (link == null) return;
    final navigator = Navigator.of(context);
    navigator.popUntil((r) => r.isFirst);
    void tab(DashboardTab t) => setState(() => _index = DashboardTab.values.indexOf(t));
    switch (link.target) {
      case WidgetTarget.home:
        tab(DashboardTab.home);
      case WidgetTarget.timetable:
        tab(DashboardTab.timetable);
        if (link.day != null) TabRequests.day.value = link.day;
      case WidgetTarget.grades:
        tab(DashboardTab.grades);
      case WidgetTarget.absences:
        tab(DashboardTab.absences);
      case WidgetTarget.account:
        tab(DashboardTab.account);
      case WidgetTarget.reportAbsence:
        tab(DashboardTab.absences);
        TabRequests.reportAbsence.value = true;
      case WidgetTarget.documents:
        navigator.push(SchulyRoute<void>(builder: (_) => const DocumentsScreen()));
      case WidgetTarget.authenticator:
        navigator.push(SchulyRoute<void>(builder: (_) => const AuthenticatorVaultScreen()));
      case WidgetTarget.studentId:
        final me = SchoolDataService.instance.me;
        final active = ActiveAccountService.instance.active;
        unawaited(openStudentId(context, me == null ? null : StudentId.fromProfile(me, schoolName: active?.fullName ?? me.schoolName, photoUrl: _pictureUrl)));
    }
  }

  String? _lastSchoolId;
  void _onActiveChanged() {
    final active = ActiveAccountService.instance.active;
    if (!Backbone.current.can(BackboneCapability.serverAccount) && mounted && _privateTitle != active?.name) {
      setState(() {
        _privateTitle = active?.name;
      });
    }
    final id = active?.id;
    if (id != _lastSchoolId) {
      _lastSchoolId = id;
      SchoolDataService.instance.refresh();
    }
  }

  Future<void> _bootstrap() async {
    // Without a Schuly account the name comes from the active school, and there is no server to ask for schools.
    if (!Backbone.current.can(BackboneCapability.serverAccount)) {
      unawaited(LinkedAccountsController.instance.load());
      await ActiveAccountService.instance.refresh();
      final active = ActiveAccountService.instance.active;
      if (mounted) {
        setState(() {
          _privateTitle = active?.name;
        });
      }
      await SchoolDataService.instance.refresh();
      return;
    }

    await _loadProfile();
    unawaited(LinkedAccountsController.instance.load());

    final svc = ActiveAccountService.instance;
    await svc.refresh();
    if (!mounted) return;
    if (svc.schools.isEmpty) {
      // Empty only counts when the server actually answered - a cold start with no
      // network must not greet the user with the add-school flow.
      if (svc.error != null) {
        SchoolDataService.instance.settle();
        return;
      }
      await SchoolDataService.instance.refresh();
      if (mounted) await runAddAccountFlow(context);
    }
  }

  /// Starts the load over. The school data has to be asked for as well: an unchanged active school does not refresh it.
  Future<void> _retryLoad() async {
    await _bootstrap();
    if (mounted && Backbone.current.can(BackboneCapability.crossDeviceSync) && ActiveAccountService.instance.schools.isNotEmpty) await SchoolDataService.instance.refresh();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;

    return AnimatedBuilder(
      animation: Listenable.merge([
        ActiveAccountService.instance,
        SchoolDataService.instance,
        LinkedAccountsController.instance,
      ]),
      builder: (context, _) {
        final data = SchoolDataService.instance;

        final pages = [
          const HomePage(),
          const TimetablePage(),
          const GradesPage(),
          const AbsencesPage(),
          AccountPage(
            pictureUrl: _pictureUrl,
            userName: _userName,
            userEmail: _userEmail,
            onSignOut: widget.onSignOut,
            visible: _index == 4,
            onProfileChanged: _loadProfile,
          ),
        ];

        final media = MediaQuery.of(context);
        // The pages scroll under the school button and the tab bar; the padding tells them how much is covered.
        Widget body = MediaQuery(
          data: media.copyWith(padding: media.padding + const EdgeInsets.only(top: kTopBar, bottom: kNavBar)),
          child: PageNotices(
            notices: [
              if (data.reauth != null) ReauthBanner(request: data.reauth!),
              if (Backbone.current.can(BackboneCapability.crossDeviceSync) && LinkedAccountsController.instance.syncing) const SyncingBanner(),
            ],
            child: TabPages(index: _index, children: pages),
          ),
        );
        if (data.error != null && data.me == null) {
          body = Stack(children: [
            body,
            Positioned.fill(
              child: ColoredBox(
                color: colors.background,
                child: LoadFailure(error: data.error!, onRetry: _retryLoad),
              ),
            ),
          ]);
        } else if (!data.hasLoaded) {
          body = Stack(children: [
            body,
            Positioned.fill(
              child: ColoredBox(
                color: colors.background,
                child: LoadingWithRetry(onRetry: _retryLoad),
              ),
            ),
          ]);
        }

        final t = AppLocalizations.of(context)!;
        final avatarName = _userName ?? SchoolDataService.instance.meName ?? _privateTitle;
        Widget Function(Color) icon(IconData data) => (color) => Icon(data, size: 23, color: color);

        return DashboardScope(
          userName: _userName,
          userEmail: _userEmail,
          pictureUrl: _pictureUrl,
          privateTitle: _privateTitle,
          onSignOut: widget.onSignOut,
          child: FScaffold(
            childPad: false,
            child: Stack(
              children: [
                Positioned.fill(child: body),
                Positioned(top: media.padding.top + 8, left: kGutter, width: 210, child: const Align(alignment: Alignment.centerLeft, child: SchoolHeader())),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: media.padding.bottom,
                  child: SchulyNavBar(
                    index: _index,
                    onChange: (i) => setState(() => _index = i),
                    items: [
                      (icon(FLucideIcons.house), t.tabHome),
                      (icon(FLucideIcons.calendar), t.tabTimetable),
                      (icon(FLucideIcons.chartNoAxesColumn), t.tabGrades),
                      (icon(FLucideIcons.userX), t.tabAbsences),
                      ((color) => Avatar(url: _pictureUrl, name: avatarName, size: 25, ring: color), t.tabAccount),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
