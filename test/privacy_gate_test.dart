import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:schuly/l10n/app_localizations.dart';
import 'package:schuly/services/app_mode_service.dart';
import 'package:schuly/services/backbone/school_backbone.dart';
import 'package:schuly/services/privacy_notice_service.dart';
import 'package:schuly/services/private_account_store.dart';
import 'package:schuly/services/secure_store.dart';
import 'package:schuly/ui/core/ui/root_screen.dart';
import 'package:schuly/ui/dashboard/dashboard_screen.dart';
import 'package:schuly/ui/privacy/privacy_notice_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes/fake_backbone.dart';

class _MapStore implements SecureKeyValue {
  final Map<String, String> values = {};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> delete(String key) async => values.remove(key);

  @override
  Future<void> deleteAll() async => values.clear();
}

class _SlowBackend implements PrivacyNoticeBackend {
  final answer = Completer<PrivacyNoticeInfo?>();

  @override
  Future<PrivacyNoticeInfo?> fetchForAccount() => answer.future;

  @override
  Future<void> acceptForAccount(String version, bool swissSchoolConfirmed) async {}

  @override
  Future<PrivacyNoticeInfo?> fetchPublic() => answer.future;
}

Widget _app() => MaterialApp(
  localizationsDelegates: const [...AppLocalizations.localizationsDelegates, ...FLocalizations.localizationsDelegates],
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('en'),
  builder: (context, child) => FTheme(data: FTheme.neutral.light.touch, child: FToaster(child: child!)),
  home: const RootScreen(),
);

void main() {
  late _SlowBackend backend;
  late PrivacyNoticeService previous;

  setUp(() async {
    SharedPreferences.setMockInitialValues({'onboarding.seen.v1': true});
    SecureStore.useBackend(_MapStore());
    await AppModeService.instance.setMode(AppMode.private);
    await PrivateAccountStore.instance.save(const PrivateAccount(systemKey: 's', loginMethod: 'm', baseUrl: 'https://x', displayName: 'X', statelessBasePath: '/p'));
    Backbone.debugOverride = const FakeBackbone({});
    backend = _SlowBackend();
    previous = PrivacyNoticeService.instance;
    PrivacyNoticeService.instance = PrivacyNoticeService(backend);
  });

  tearDown(() async {
    PrivacyNoticeService.instance = previous;
    Backbone.debugOverride = null;
    RootScreen.noticeTimeout = const Duration(seconds: 6);
    await AppModeService.instance.setMode(AppMode.account);
  });

  testWidgets('an open notice is shown before the dashboard ever mounts', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pump(const Duration(milliseconds: 100));

    // Signed in, but the notice is not known yet: a spinner, never the dashboard.
    expect(find.byType(FCircularProgress), findsOneWidget);
    expect(find.byType(DashboardScreen), findsNothing);

    backend.answer.complete(const PrivacyNoticeInfo(version: 'v1', url: kPrivacyPolicyUrl, swissSchoolConfirmationRequired: false));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(PrivacyNoticeScreen), findsOneWidget);
    expect(find.byType(DashboardScreen), findsNothing);
  });

  testWidgets('a notice check that never answers does not keep anyone out', (tester) async {
    RootScreen.noticeTimeout = const Duration(seconds: 2);
    await tester.pumpWidget(_app());
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(DashboardScreen), findsNothing);

    await tester.pump(const Duration(seconds: 3));
    expect(find.byType(PrivacyNoticeScreen), findsNothing);
    expect(find.byType(DashboardScreen), findsOneWidget);
    // Let the dashboard's own startup work end.
    await tester.pump(const Duration(seconds: 5));
  });
}
