import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:schuly/l10n/app_localizations.dart';
import 'package:schuly/ui/core/theme/schuly_theme.dart';
import 'package:schuly/ui/core/ui/month_calendar.dart';

void main() {
  test('a month shows six weeks from the Monday before it', () {
    expect(weeksOfMonth(DateTime(2026, 12, 22)).first, DateTime(2026, 11, 30));
    expect(weeksOfMonth(DateTime(2027, 2)).first, DateTime(2027, 2));
    expect(weeksOfMonth(DateTime(2027, 2)), hasLength(6));
  });

  testWidgets('week numbers, arrows, both dropdowns and a day', (tester) async {
    DateTime? picked;
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: const [...AppLocalizations.localizationsDelegates, ...FLocalizations.localizationsDelegates],
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => FTheme(data: buildSchulyTheme(Brightness.dark, AppAccent.schuly), child: child!),
      home: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(width: 320, child: MonthCalendar(value: DateTime(2026, 12, 22), first: DateTime(2024), last: DateTime(2028, 12, 31), onPick: (d) => picked = d)),
      ),
    ));
    expect(find.text('52'), findsOneWidget);
    expect(find.text('December'), findsOneWidget);

    await tester.tap(find.byIcon(FLucideIcons.chevronRight));
    await tester.pumpAndSettle();
    expect(find.text('January'), findsOneWidget);
    expect(find.text('2027'), findsOneWidget);

    await tester.tap(find.text('January'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('March'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2027'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2025'));
    await tester.pumpAndSettle();
    expect(find.text('March'), findsOneWidget);

    await tester.tap(find.text('17'));
    expect(picked, DateTime(2025, 3, 17));
    await tester.pump(const Duration(seconds: 1));
  });
}
