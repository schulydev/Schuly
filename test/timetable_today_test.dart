import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:schuly/l10n/app_localizations.dart';
import 'package:schuly/services/school_data_service.dart';
import 'package:schuly/ui/core/theme/schuly_theme.dart';
import 'package:schuly/ui/timetable/timetable_page.dart';
import 'package:schuly_api/schuly_api.dart';

void main() {
  tearDown(SchoolDataService.instance.clear);

  testWidgets('Today shows only on another day and leads back', (tester) async {
    final now = DateTime.now();
    AgendaEntryDto lesson(int inDays) => AgendaEntryDto((b) => b
      ..title = inDays == 0 ? 'Now' : 'Later'
      ..entryType = AgendaEntryType.lesson
      ..date = DateTime(now.year, now.month, now.day + inDays, 8)
      ..endDate = DateTime(now.year, now.month, now.day + inDays, 9));
    // One lesson on every day of the week, so the timetable pages through weekends too.
    SchoolDataService.instance.setForTest(agenda: [for (var i = 0; i < 7; i++) lesson(i)]);
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: const [...AppLocalizations.localizationsDelegates, ...FLocalizations.localizationsDelegates],
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => FTheme(data: buildSchulyTheme(Brightness.dark, AppAccent.schuly), child: child!),
      home: const TimetablePage(),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Today'), findsNothing);

    await tester.fling(find.byType(PageView), const Offset(-500, 0), 2000);
    await tester.pumpAndSettle();
    expect(find.text('Later'), findsOneWidget);

    await tester.tap(find.text('Today'));
    await tester.pumpAndSettle();
    expect(find.text('Now'), findsWidgets);
    expect(find.text('Today'), findsNothing);
  });
}
