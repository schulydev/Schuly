import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';

/// Where a tap on a home screen widget leads. The URL is `schulywidget://open/<target>`, a timetable one may carry `?day=yyyy-MM-dd`.
enum WidgetTarget { home, timetable, grades, absences, account, studentId, authenticator, reportAbsence, documents }

class WidgetLink {
  const WidgetLink(this.target, {this.day, required this.at});

  final WidgetTarget target;
  final DateTime? day;

  /// When the tap happened, so a link that nobody could act on (signed out) does not fire much later.
  final DateTime at;

  /// Null for a URL that is not ours or names a target that does not exist.
  static WidgetLink? parse(Uri uri, DateTime now) {
    if (uri.scheme != 'schulywidget') return null;
    final name = uri.pathSegments.isNotEmpty ? uri.pathSegments.first : uri.host == 'open' ? '' : uri.host;
    final target = WidgetTarget.values.where((t) => t.name == name).firstOrNull;
    if (target == null) return null;
    final raw = uri.queryParameters['day'];
    final parsed = raw == null ? null : DateTime.tryParse(raw);
    return WidgetLink(target, day: parsed == null ? null : DateTime(parsed.year, parsed.month, parsed.day), at: now);
  }
}

/// Takes the widget taps, cold start and warm, and keeps the latest until the dashboard has acted on it. The dashboard only
/// exists once the user is signed in, so a tap on a signed-out app waits for that, up to [lifetime].
class WidgetLinks {
  WidgetLinks._();
  static final WidgetLinks instance = WidgetLinks._();

  static const Duration lifetime = Duration(minutes: 2);

  final ValueNotifier<WidgetLink?> pending = ValueNotifier(null);

  StreamSubscription<Uri?>? _sub;

  Future<void> start() async {
    if (_sub != null) return;
    try {
      _sub = HomeWidget.widgetClicked.listen(handle);
      handle(await HomeWidget.initiallyLaunchedFromHomeWidget());
    } catch (e) {
      debugPrint('Widgets: links not available ($e)');
    }
  }

  void handle(Uri? uri) {
    if (uri == null) return;
    final link = WidgetLink.parse(uri, DateTime.now());
    if (link != null) pending.value = link;
  }

  /// The link to act on, taken off the shelf; null when there is none or it is too old.
  WidgetLink? take() {
    final link = pending.value;
    pending.value = null;
    if (link == null || DateTime.now().difference(link.at) > lifetime) return null;
    return link;
  }
}
