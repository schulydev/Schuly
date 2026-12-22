import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schuly/l10n/app_localizations_en.dart';
import 'package:schuly/ui/widgets_config/widget_config.dart';
import 'package:schuly/ui/widgets_config/widget_config_app.dart';

late ui.Image _picture;

class _FakeChannel extends WidgetConfigChannel {
  _FakeChannel(this.family, this.config);

  final String family;
  final Map<String, Object?> config;
  Map<String, Object?>? saved;
  final List<Map<String, Object?>> rendered = [];

  @override
  Future<WidgetSetup> load() async => WidgetSetup(family: family, size: const Size(160, 200), config: config, subjects: const ['Maths', 'English'], actions: const ['studentId', 'authenticator', 'grades']);

  @override
  Future<ui.Image> render(Map<String, Object?> config, Size size, {required bool night, double scale = 1}) async {
    rendered.add(config);
    return _picture;
  }

  @override
  Future<void> save(Map<String, Object?> config) async => saved = config;
}

Map<String, Object?> _config([Map<String, Object?> change = const {}]) => {
      'view': 'auto', 'theme': 'system', 'fill': 'card', 'opacity': 100, 'accent': null, 'label': true, 'decimals': 1, 'subject': null, 'subjects': <String>[],
      'breaks': true, 'room': true, 'teacher': true, 'past': true, 'tests': true, 'events': true, 'holidays': true, 'name': true, 'school': true, 'actions': <String>[], 'split': false, ...change,
    };

Future<void> _open(WidgetTester tester, _FakeChannel channel) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.625;
  addTearDown(tester.view.reset);
  _picture = (await tester.runAsync(() => createTestImage(width: 4, height: 5)))!;
  await tester.pumpWidget(WidgetConfigApp(channel: channel));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('A picked layout is drawn and saved', (tester) async {
    final channel = _FakeChannel('grades', _config());
    await _open(tester, channel);
    await tester.tap(find.text('With graph'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(channel.rendered.map((c) => c['view']), contains('graph'));
    await tester.tap(find.text('Done'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(channel.saved!['view'], 'graph');
    expect(channel.saved!['decimals'], 1, reason: 'what was not touched stays');
  });

  testWidgets('Actions are added and taken out, but never the last one', (tester) async {
    final channel = _FakeChannel('actions', _config({'view': 'round', 'actions': ['authenticator']}));
    await _open(tester, channel);
    expect(find.text('Separate cards'), findsNothing, reason: 'one action has nothing to separate');
    await tester.tap(find.bySemanticsLabel('Remove').first, warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Grades'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Done'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(channel.saved!['actions'], ['authenticator', 'grades']);
  });

  test('Every switch and view the screen offers is one the native side knows', () {
    final kotlin = File('android/app/src/main/kotlin/com/schuly/app/widgets/Config.kt').readAsStringSync();
    final drawing = [for (final f in Directory('android/app/src/main/kotlin/com/schuly/app/widgets').listSync().whereType<File>()) f.readAsStringSync()].join();
    final t = AppLocalizationsEn();
    for (final family in ['today', 'grades', 'upcoming', 'studentId', 'actions']) {
      for (final (view, _) in widgetViews(t, family)) {
        // The first or last view of a family is what the drawing falls back to, so it need not be named there.
        if (!const ['auto', 'card', 'round', 'lesson', 'list'].contains(view)) expect(drawing, contains('"$view"'), reason: '$family $view');
        final setup = WidgetSetup(family: family, size: const Size(1, 1), config: _config({'view': view, 'actions': ['a', 'b']}), subjects: const [], actions: const []);
        for (final (key, _) in widgetSwitches(t, setup)) {
          expect(kotlin, contains('"$key"'), reason: '$family $view');
        }
      }
    }
  });

  test('The setup reads what the native side sends', () {
    final s = WidgetSetup.fromJson(jsonEncode({'family': 'today', 'width': 160, 'height': 200.5, 'config': {'view': 'week', 'room': false}, 'subjects': ['Maths'], 'actions': <String>[]}));
    expect(s.size, const Size(160, 200.5));
    expect(s.view, 'week');
    expect(s.on('room'), isFalse);
    expect(s.copyWith({'room': true}).on('room'), isTrue);
  });
}
