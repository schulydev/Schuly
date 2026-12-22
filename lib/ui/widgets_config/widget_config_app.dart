import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import '../../l10n/app_localizations.dart';
import '../../services/theme_service.dart';
import '../core/theme/schuly_theme.dart';
import 'widget_config.dart';
import 'widget_config_screen.dart';

/// The app around the widget settings: the user's theme, and nothing behind the screen, so the wallpaper shows.
class WidgetConfigApp extends StatelessWidget {
  const WidgetConfigApp({super.key, this.channel = const WidgetConfigChannel()});

  final WidgetConfigChannel channel;

  @override
  Widget build(BuildContext context) => WidgetsApp(
        color: const Color(0x00000000),
        localizationsDelegates: const [...AppLocalizations.localizationsDelegates, ...FLocalizations.localizationsDelegates],
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) {
          final dark = switch (ThemeService.instance.mode) { ThemeMode.dark => true, ThemeMode.light => false, _ => MediaQuery.platformBrightnessOf(context) == Brightness.dark };
          return FTheme(data: buildSchulyTheme(dark ? Brightness.dark : Brightness.light, ThemeService.instance.accent), child: child!);
        },
        // A page route of its own would paint a background.
        onGenerateRoute: (_) => PageRouteBuilder<void>(opaque: false, transitionDuration: Duration.zero, pageBuilder: (_, _, _) => WidgetConfigScreen(channel: channel)),
      );
}
