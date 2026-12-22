import 'dart:async';

import 'package:flutter/foundation.dart' show LicenseEntryWithLineBreaks, LicenseRegistry;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:forui/forui.dart';

import 'config/backend_config.dart';
import 'l10n/app_localizations.dart';
import 'services/app_mode_service.dart';
import 'services/firebase_push.dart';
import 'services/school_data_service.dart';
import 'services/theme_service.dart';
import 'services/toast_service.dart';
import 'services/update/required_update_service.dart';
import 'services/update/update_service.dart';
import 'services/widgets/widget_links.dart';
import 'services/widgets/widget_service.dart';
import 'ui/core/theme/schuly_theme.dart';
import 'ui/core/ui/root_screen.dart';
import 'ui/update/required_update_screen.dart';
import 'ui/update/update_sheet.dart';
import 'ui/widgets_config/widget_config_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(const ['Geist'], await rootBundle.loadString('assets/fonts/OFL.txt'));
  });
  // Nothing before runApp may keep the app on its splash screen: each step is
  // bounded and a failed step keeps its defaults.
  await _startupStep('backend config', BackendConfig.load);
  await _startupStep('app mode', AppModeService.instance.load);
  await _startupStep('theme', ThemeService.instance.load);
  await _startupStep('cached school data', SchoolDataService.instance.loadCached);
  await _startupStep('updates', UpdateService.instance.load);
  await _startupStep('widget links', WidgetLinks.instance.start);
  UpdateService.instance.presenter = presentUpdate;
  runApp(const SchulyApp());
  // Update check runs after the first frame so it never delays startup or races the navigator.
  WidgetsBinding.instance.addPostFrameCallback(
    (_) => UpdateService.instance.start(),
  );
  // Asks the server whether this version is still supported; offline it lets the app in.
  RequiredUpdateService.instance.start();
  unawaited(WidgetService.instance.start());
  // Firebase touches disk and the network, so it starts after the first frame
  // and never delays startup.
  unawaited(startPush());
}

/// The settings of a home screen widget, which Android opens in an activity of their own (WidgetConfigActivity).
@pragma('vm:entry-point')
Future<void> widgetConfigMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  await _startupStep('theme', ThemeService.instance.load);
  runApp(const WidgetConfigApp());
}

Future<void> _startupStep(String name, Future<void> Function() step) async {
  try {
    await step().timeout(const Duration(seconds: 5));
  } catch (e) {
    debugPrint('Startup: $name skipped ($e)');
  }
}

class SchulyApp extends StatelessWidget {
  const SchulyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: ThemeService.instance,
      builder: (context, _) {
        return MaterialApp(
          navigatorKey: ToastService.navigatorKey,
          onGenerateTitle: (context) => AppLocalizations.of(context)!.appTitle,
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            ...FLocalizations.localizationsDelegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          themeMode: ThemeService.instance.mode,
          // ignore: experimental_member_use
          theme: buildSchulyTheme(Brightness.light, ThemeService.instance.accent).toApproximateMaterialTheme(),
          // ignore: experimental_member_use
          darkTheme: buildSchulyTheme(Brightness.dark, ThemeService.instance.accent).toApproximateMaterialTheme(),
          builder: (ctx, child) {
            final mode = ThemeService.instance.mode;
            final platformDark =
                MediaQuery.platformBrightnessOf(ctx) == Brightness.dark;
            final isDark =
                mode == ThemeMode.dark ||
                (mode == ThemeMode.system && platformDark);
            final theme = buildSchulyTheme(isDark ? Brightness.dark : Brightness.light, ThemeService.instance.accent);
            return FTheme(
              data: theme,
              child: FToaster(
                style: const .delta(toastAlignment: FToastAlignment.topCenter),
                child: RequiredUpdateGate(child: child!),
              ),
            );
          },
          home: const RootScreen(),
        );
      },
    );
  }
}
