import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:schuly/l10n/app_localizations.dart';
import 'package:schuly/ui/core/theme/schuly_theme.dart';
import 'package:schuly/ui/core/ui/month_calendar.dart';
import 'package:schuly/ui/core/ui/pair_field.dart';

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

  for (final (label, start) in [('From', 'Tue, 22.12.'), ('Until', 'Wed, 23.12.')]) {
    testWidgets('dragging over days sets both ends, opened from $label, also inside a scrolling sheet', (tester) async {
      var from = DateTime(2026, 12, 22), until = DateTime(2026, 12, 23);
      await tester.pumpWidget(MaterialApp(
        localizationsDelegates: const [...AppLocalizations.localizationsDelegates, ...FLocalizations.localizationsDelegates],
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => FTheme(data: buildSchulyTheme(Brightness.dark, AppAccent.schuly), child: child!),
        home: SingleChildScrollView(
          child: StatefulBuilder(
            builder: (context, setState) => DateRangeField(
              labels: ('From', 'Until'),
              from: from,
              until: until,
              first: DateTime(2025),
              last: DateTime(2027, 12, 31),
              onChanged: (a, b) => setState(() => (from, until) = (a, b)),
            ),
          ),
        ),
      ));
      await tester.tap(find.text(start));
      await tester.pumpAndSettle();

      // Straight down and backwards: from Thursday the 17th up to Wednesday the 9th.
      final drag = await tester.startGesture(tester.getCenter(find.text('17')));
      for (final day in ['16', '9']) {
        await drag.moveTo(tester.getCenter(find.text(day).first));
        await tester.pump();
      }
      await drag.up();
      await tester.pumpAndSettle();
      expect((from, until), (DateTime(2026, 12, 9), DateTime(2026, 12, 17)));
      await tester.pump(const Duration(seconds: 1));
    });
  }
}
