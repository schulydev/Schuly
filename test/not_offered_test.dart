import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:schuly/l10n/app_localizations.dart';
import 'package:schuly/services/backbone/private_backbone.dart';
import 'package:schuly/services/backbone/school_bundle.dart';
import 'package:schuly/services/school_data_service.dart';
import 'package:schuly/services/scrape_proxy_client.dart';
import 'package:schuly/services/secure_store.dart';
import 'package:schuly/ui/absences/absences_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _EmptyStore implements SecureKeyValue {
  @override
  Future<String?> read(String key) async => null;

  @override
  Future<void> write(String key, String value) async {}

  @override
  Future<void> delete(String key) async {}

  @override
  Future<void> deleteAll() async {}
}

Widget _host(Widget page) => MaterialApp(
  localizationsDelegates: const [...AppLocalizations.localizationsDelegates, ...FLocalizations.localizationsDelegates],
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('en'),
  builder: (context, child) => FTheme(data: FThemes.zinc.light, child: FToaster(child: child!)),
  home: Material(child: page),
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SecureStore.useBackend(_EmptyStore());
    SchoolDataService.instance.clear();
  });
  tearDown(SchoolDataService.instance.clear);

  test('a scrape answer marks what the system does not offer, a token answer does not', () {
    final scrape = PrivateBackbone.fromScrape(ScrapeData());
    expect(scrape.notOffered, {BundleSection.absences, BundleSection.reports, BundleSection.documents});
    expect(scrape.mergedOnto(SchoolBundle.empty).notOffered, scrape.notOffered);
  });

  testWidgets('absences the school does not offer say so instead of "No absences"', (tester) async {
    SchoolDataService.instance.setForTest(notOffered: {BundleSection.absences});
    await tester.pumpWidget(_host(const AbsencesPage()));
    await tester.pump();

    expect(find.text('Not offered by your school'), findsOneWidget);
    expect(find.text('No absences'), findsNothing);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('a school that offers absences but has none still says "No absences"', (tester) async {
    SchoolDataService.instance.setForTest();
    await tester.pumpWidget(_host(const AbsencesPage()));
    await tester.pump();

    expect(find.text('No absences'), findsOneWidget);
    expect(find.text('Not offered by your school'), findsNothing);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump(const Duration(seconds: 1));
  });
}
