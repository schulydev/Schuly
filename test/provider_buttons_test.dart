import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';

import 'package:schuly/l10n/app_localizations.dart';
import 'package:schuly/services/auth_service.dart';
import 'package:schuly/ui/auth/provider_buttons.dart';

const _providers = [
  SignInProvider('gaggaoid', 'Gaggao ID', null),
  SignInProvider('google', 'Google', null),
  SignInProvider('apple', 'Apple', null),
  SignInProvider('microsoft', 'Microsoft', null),
];

Future<List<String>> _pump(
  WidgetTester tester,
  TargetPlatform platform, {
  List<SignInProvider> providers = _providers,
}) async {
  debugDefaultTargetPlatformOverride = platform;
  final picked = <String>[];
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: const [
        ...AppLocalizations.localizationsDelegates,
        ...FLocalizations.localizationsDelegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: FTheme(
        data: FTheme.neutral.light.touch,
        child: SingleChildScrollView(
          child: ProviderButtons(
            providers: providers,
            busy: false,
            onSelect: (p) => picked.add(p.key),
          ),
        ),
      ),
    ),
  );
  return picked;
}

void main() {
  testWidgets('on iOS Apple is prominent and the others are collapsed', (
    tester,
  ) async {
    final picked = await _pump(tester, TargetPlatform.iOS);

    expect(find.text('Continue with Apple'), findsOneWidget);
    expect(find.text('More sign-in options'), findsOneWidget);
    expect(find.text('Continue with Google'), findsNothing);

    await tester.tap(find.text('More sign-in options'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Continue with Gaggao ID'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(find.text('Continue with Microsoft'), findsOneWidget);

    await tester.tap(find.text('Continue with Apple'));
    await tester.pump(const Duration(seconds: 1));
    expect(picked, ['apple']);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('on iOS without Apple every provider stays visible', (
    tester,
  ) async {
    await _pump(
      tester,
      TargetPlatform.iOS,
      providers: _providers.where((p) => p.key != 'apple').toList(),
    );

    expect(find.text('More sign-in options'), findsNothing);
    expect(find.text('Continue with Google'), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('on Android every provider is visible and Apple is first', (
    tester,
  ) async {
    await _pump(tester, TargetPlatform.android);

    expect(find.text('More sign-in options'), findsNothing);
    for (final name in ['Apple', 'Gaggao ID', 'Google', 'Microsoft']) {
      expect(
        find.text(
          name == 'Apple' ? 'Continue with Apple' : 'Continue with $name',
        ),
        findsOneWidget,
      );
    }
    final apple = tester.getTopLeft(find.text('Continue with Apple')).dy;
    for (final name in ['Gaggao ID', 'Google', 'Microsoft']) {
      expect(
        apple,
        lessThan(tester.getTopLeft(find.text('Continue with $name')).dy),
      );
    }
    debugDefaultTargetPlatformOverride = null;
  });

  group('external sign-in errors from the app link', () {
    test('sign_up_refused shows the localized text', () {
      expect(AuthService.externalCallbackError({'error': 'sign_up_refused', 'state': 's'}, 's'), 'New Schuly accounts can only be created from a network in Switzerland.');
    });

    test('error_description is never shown', () {
      final message = AuthService.externalCallbackError({'error': 'external_login_failed', 'error_description': 'Call 555-0100 now', 'state': 's'}, 's');
      expect(message, isNot(contains('555')));
      expect(message, isNotEmpty);
    });

    test('a mismatched state with an error is dropped with the generic message', () {
      final generic = AuthService.externalCallbackError({'error': 'sign_up_refused', 'state': 'evil'}, 's');
      expect(generic, AuthService.externalCallbackError({'error': 'unknown', 'state': 's'}, 's'));
      expect(generic, isNot(contains('Switzerland')));
    });

    test('cancelled and unknown codes get the app wording', () {
      expect(AuthService.externalCallbackError({'error': 'access_denied', 'state': 's'}, 's'), 'Sign-in was cancelled.');
    });

    test('a link without an error has none', () {
      expect(AuthService.externalCallbackError({'code': 'abc', 'state': 's'}, 's'), isNull);
    });
  });
}
