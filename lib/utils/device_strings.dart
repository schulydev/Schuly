import 'dart:ui' show Locale, PlatformDispatcher;

import '../l10n/app_localizations.dart';

/// The app's strings in the device language, for code that has no `BuildContext` (services, toasts).
AppLocalizations deviceStrings() {
  try {
    return lookupAppLocalizations(PlatformDispatcher.instance.locale);
  } catch (_) {
    return lookupAppLocalizations(const Locale('en'));
  }
}
