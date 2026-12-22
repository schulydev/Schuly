import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:schuly/l10n/app_localizations.dart';
import 'package:schuly/ui/onboarding/onboarding_screen.dart';

Widget _app(OnboardingScreen screen) => MaterialApp(
  localizationsDelegates: const [...AppLocalizations.localizationsDelegates, ...FLocalizations.localizationsDelegates],
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('en'),
  builder: (context, child) => FTheme(data: FTheme.neutral.light.touch, child: FToaster(child: child!)),
  home: screen,
);

Future<void> _tap(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text));
  await tester.pumpAndSettle();
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

Future<void> _toModePage(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
  }
}

void main() {
  testWidgets('the mode is asked right after the intro, before any server', (tester) async {
    await tester.pumpWidget(_app(OnboardingScreen(onChooseAccount: () async {}, onChoosePrivate: () async {})));
    await tester.pumpAndSettle();
    expect(find.text('Welcome to Schuly'), findsOneWidget);

    await _toModePage(tester);

    expect(find.text('How do you want to use Schuly?'), findsOneWidget);
    expect(find.text('Schuly account'), findsOneWidget);
    expect(find.text('Private mode'), findsOneWidget);
    expect(find.text('Which server?'), findsNothing);
  });

  testWidgets('the server is an Advanced option, collapsed by default', (tester) async {
    await tester.pumpWidget(_app(OnboardingScreen(onChooseAccount: () async {}, onChoosePrivate: () async {})));
    await tester.pumpAndSettle();
    await _toModePage(tester);

    expect(find.text('Advanced'), findsOneWidget);
    expect(find.text('Schuly Cloud'), findsNothing);
    expect(find.text('Self-hosted'), findsNothing);
    expect(find.text('Backend URL'), findsNothing);

    await _tap(tester, 'Advanced');
    expect(find.text('Schuly Cloud'), findsOneWidget);
    expect(find.text('Self-hosted'), findsOneWidget);
    expect(find.text('Backend URL'), findsNothing);

    await _tap(tester, 'Self-hosted');
    expect(find.text('Backend URL'), findsOneWidget);
  });

  testWidgets('each mode card hands over to its own path without touching the server', (tester) async {
    var account = 0;
    var private = 0;
    await tester.pumpWidget(_app(OnboardingScreen(onChooseAccount: () async => account++, onChoosePrivate: () async => private++)));
    await tester.pumpAndSettle();
    await _toModePage(tester);

    await _tap(tester, 'Private mode');
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect((account, private), (0, 1));

    await _tap(tester, 'Schuly account');
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect((account, private), (1, 1));
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('an unusable self-hosted address keeps the user on the mode page', (tester) async {
    var chosen = 0;
    await tester.pumpWidget(_app(OnboardingScreen(onChooseAccount: () async => chosen++, onChoosePrivate: () async => chosen++)));
    await tester.pumpAndSettle();
    await _toModePage(tester);

    await _tap(tester, 'Advanced');
    await _tap(tester, 'Self-hosted');
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();

    expect(chosen, 0);
    expect(find.textContaining('valid http(s) URL'), findsOneWidget);
  });
}
