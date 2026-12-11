import 'dart:io' show Platform;

import 'package:flutter/services.dart';
import 'package:in_app_update/in_app_update.dart';

import '../../config/distribution.dart';

/// Whether Google Play's immediate update can start: an update Play offers for an immediate install, or one the app
/// started before and that stalled (Google asks apps to resume those).
bool canStartImmediate(UpdateAvailability availability, {required bool immediateAllowed}) =>
    availability == UpdateAvailability.developerTriggeredUpdateInProgress ||
    (availability == UpdateAvailability.updateAvailable && immediateAllowed);

/// Google Play's full-screen immediate update, for an app the server no longer works with. Only in Play builds on
/// Android, and only when the app was installed from Play; anywhere else Play has no update to give.
///
/// Returns true when Play took over: it installed the update, or the user cancelled it in Play's screen. Returns
/// false when Play has no update for this app now (not rolled out to this user yet, not installed from Play, the
/// API not available), so the caller opens the store page instead.
///
/// With [onlyStalled], only an update that is already in progress is resumed, so coming back to the app does not
/// ask again after the user cancelled.
Future<bool> startPlayImmediateUpdate({bool onlyStalled = false}) async {
  if (!storeBuild || !Platform.isAndroid) return false;
  try {
    // Each check result starts one update only, so a new check comes before every try.
    final info = await InAppUpdate.checkForUpdate();
    final stalled = info.updateAvailability == UpdateAvailability.developerTriggeredUpdateInProgress;
    if (onlyStalled ? !stalled : !canStartImmediate(info.updateAvailability, immediateAllowed: info.immediateUpdateAllowed)) return false;
    final result = await InAppUpdate.performImmediateUpdate();
    return result != AppUpdateResult.inAppUpdateFailed;
  } on PlatformException {
    // ERROR_API_NOT_AVAILABLE when the app was not installed from Play, and other Play errors.
    return false;
  }
}
