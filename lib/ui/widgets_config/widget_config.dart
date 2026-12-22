import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';

import '../../l10n/app_localizations.dart';

/// The settings of one placed widget, as the native side keeps them (Config.kt). The map is edited as it is: the native side knows every
/// key and its default, this screen only the ones it offers.
class WidgetSetup {
  const WidgetSetup({required this.family, required this.size, required this.config, required this.subjects, required this.actions});

  factory WidgetSetup.fromJson(String json) {
    final m = jsonDecode(json) as Map<String, dynamic>;
    return WidgetSetup(
      family: m['family'] as String,
      size: ui.Size((m['width'] as num).toDouble(), (m['height'] as num).toDouble()),
      config: (m['config'] as Map).cast<String, Object?>(),
      subjects: (m['subjects'] as List).cast<String>(),
      actions: (m['actions'] as List).cast<String>(),
    );
  }

  final String family;

  /// In dp, as the launcher shows it.
  final ui.Size size;
  final Map<String, Object?> config;
  final List<String> subjects;

  /// What the school offers.
  final List<String> actions;

  String get view => config['view']! as String;
  bool on(String key) => config[key] as bool? ?? false;
  List<String> list(String key) => (config[key] as List? ?? const []).cast<String>();

  WidgetSetup copyWith(Map<String, Object?> change) => WidgetSetup(family: family, size: size, config: {...config, ...change}, subjects: subjects, actions: actions);
}

/// The views a family has, in the order they are offered.
List<(String, String)> widgetViews(AppLocalizations t, String family) => switch (family) {
      'today' => [('auto', t.widgetViewAuto), ('lesson', t.widgetViewLesson), ('next', t.widgetViewLessonNext), ('day', t.widgetViewDay), ('week', t.widgetViewWeek)],
      'grades' => [('auto', t.widgetViewAuto), ('average', t.widgetViewAverage), ('graph', t.widgetViewGraph), ('newest', t.widgetViewNewest), ('subjects', t.widgetViewSubjects), ('subject', t.widgetViewSubject)],
      'upcoming' => [('next', t.widgetViewCountdown), ('list', t.widgetViewList)],
      'studentId' => [('card', t.widgetViewCard), ('plain', t.widgetViewPlain)],
      _ => [('art', t.widgetViewPicture), ('round', t.widgetViewButtons), ('icon', t.widgetViewIcons)],
    };

/// The switches that change something in the view that is chosen.
List<(String, String)> widgetSwitches(AppLocalizations t, WidgetSetup s) => switch ((s.family, s.view)) {
      ('today', 'week') => [('room', t.widgetOptionRoom)],
      ('today', final v) => [
          if (v != 'lesson') ('label', t.widgetOptionTitle),
          ('room', t.widgetOptionRoom),
          ('teacher', t.widgetOptionTeacher),
          if (v == 'auto' || v == 'day') ...[('breaks', t.widgetOptionBreaks), ('past', t.widgetOptionPast)],
        ],
      ('grades', 'newest') => [('label', t.widgetOptionTitle)],
      ('grades', 'subject') => [],
      ('grades', _) => [('label', t.widgetOptionLabel)],
      ('upcoming', final v) => [('tests', t.widgetOptionTests), ('events', t.widgetOptionEvents), ('holidays', t.widgetOptionHolidays), if (v == 'list') ...[('label', t.widgetOptionTitle), ('room', t.widgetOptionRoom)]],
      ('studentId', _) => [('name', t.widgetOptionName), ('school', t.widgetOptionSchool)],
      _ => [('label', t.widgetOptionLabel), if (s.list('actions').length > 1) ('split', t.widgetOptionSplit)],
    };

String widgetActionName(AppLocalizations t, String action) => switch (action) {
      'studentId' => t.studentIdTitle,
      'authenticator' => t.authenticatorTitle,
      'reportAbsence' => t.absenceReportTitle,
      'timetable' => t.tabTimetable,
      'grades' => t.tabGrades,
      'absences' => t.tabAbsences,
      'documents' => t.widgetActionDocuments,
      _ => t.widgetActionHome,
    };

/// The native side of the settings screen (WidgetConfigActivity.kt).
class WidgetConfigChannel {
  const WidgetConfigChannel();

  static const _channel = MethodChannel('com.schuly.app/widget_config');

  Future<WidgetSetup> load() async => WidgetSetup.fromJson((await _channel.invokeMethod<String>('load'))!);

  /// The widget as it will look, drawn by the code that draws it on the home screen. [scale] below 1 is for thumbnails.
  Future<ui.Image> render(Map<String, Object?> config, ui.Size size, {required bool night, double scale = 1}) async {
    final m = (await _channel.invokeMapMethod<String, Object?>('render', {'config': jsonEncode(config), 'width': size.width, 'height': size.height, 'night': night, 'scale': scale}))!;
    final buffer = await ui.ImmutableBuffer.fromUint8List(m['pixels']! as Uint8List);
    final descriptor = ui.ImageDescriptor.raw(buffer, width: m['width']! as int, height: m['height']! as int, pixelFormat: ui.PixelFormat.rgba8888);
    final frame = await (await descriptor.instantiateCodec()).getNextFrame();
    return frame.image;
  }

  Future<void> save(Map<String, Object?> config) => _channel.invokeMethod('save', {'config': jsonEncode(config)});
  Future<void> cancel() => _channel.invokeMethod('cancel');
}
