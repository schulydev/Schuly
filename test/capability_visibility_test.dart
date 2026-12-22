import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:schuly/l10n/app_localizations.dart';
import 'package:schuly/services/backbone/school_backbone.dart';
import 'package:schuly/services/push_messaging.dart';
import 'package:schuly/services/push_service.dart';
import 'package:schuly/ui/settings/notification_settings_section.dart';
import 'package:schuly/ui/settings/privacy_settings_section.dart';

import 'fakes/fake_backbone.dart';
import 'fakes/push_fakes.dart';

Widget _wrap(Widget child) => MaterialApp(
  localizationsDelegates: const [
    ...AppLocalizations.localizationsDelegates,
    ...FLocalizations.localizationsDelegates,
  ],
  supportedLocales: AppLocalizations.supportedLocales,
  home: FTheme(
    data: FTheme.neutral.light.touch,
    child: Scaffold(body: ListView(children: [child])),
  ),
);

void main() {
  tearDown(() => Backbone.debugOverride = null);

  group('privacy settings follow the capabilities', () {
    testWidgets('export and delete show when the backbone offers both', (
      tester,
    ) async {
      Backbone.debugOverride = const FakeBackbone({
        BackboneCapability.dataExport,
        BackboneCapability.accountDeletion,
      });
      await tester.pumpWidget(_wrap(const PrivacySettingsSection()));
      await tester.pumpAndSettle();

      expect(find.text('Export my data'), findsOneWidget);
      expect(find.text('Delete account'), findsOneWidget);
    });

    testWidgets('only export shows when deletion is missing', (tester) async {
      Backbone.debugOverride = const FakeBackbone({
        BackboneCapability.dataExport,
      });
      await tester.pumpWidget(_wrap(const PrivacySettingsSection()));
      await tester.pumpAndSettle();

      expect(find.text('Export my data'), findsOneWidget);
      expect(find.text('Delete account'), findsNothing);
    });

    testWidgets(
      'neither shows without the capabilities, and the screen says why',
      (tester) async {
        Backbone.debugOverride = const FakeBackbone({});
        await tester.pumpWidget(_wrap(const PrivacySettingsSection()));
        await tester.pumpAndSettle();

        expect(find.text('Export my data'), findsNothing);
        expect(find.text('Delete account'), findsNothing);
        expect(find.text('Nothing stored on our servers'), findsOneWidget);
      },
    );
  });

  group('notification settings follow the push capability', () {
    testWidgets('shown when push is offered', (tester) async {
      Backbone.debugOverride = const FakeBackbone({BackboneCapability.push});
      final service = PushService.forTest(
        messaging: FakePushMessaging()
          ..permissionResult = PushPermission.granted,
        api: FakeNotificationApi(),
        supported: false,
      );
      await tester.pumpWidget(
        _wrap(NotificationSettingsSection(service: service)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Push notifications'), findsOneWidget);
    });

    testWidgets('hidden when push is not offered', (tester) async {
      Backbone.debugOverride = const FakeBackbone({});
      final service = PushService.forTest(
        messaging: FakePushMessaging(),
        api: FakeNotificationApi(),
        supported: false,
      );
      await tester.pumpWidget(
        _wrap(NotificationSettingsSection(service: service)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Push notifications'), findsNothing);
    });
  });
}
