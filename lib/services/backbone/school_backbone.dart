import 'package:flutter/foundation.dart' show Listenable, visibleForTesting;

import '../../domain/my_school.dart';
import '../app_mode_service.dart';
import '../linked_accounts_controller.dart';
import '../linking_service.dart';
import '../reauth_request.dart';
import 'account_backbone.dart';
import 'private_backbone.dart';
import 'remote_target.dart';
import 'school_bundle.dart';

/// What a data backbone can do. Screens ask for a capability instead of checking the app mode.
enum BackboneCapability {
  /// Push notifications through the Schuly server.
  push,

  /// Schools and school data live on the Schuly server (synced in the background, shared by every device); without it they stay on this device.
  crossDeviceSync,

  /// A Schuly account exists on the server: its name, email, privacy record and sign-up notice.
  serverAccount,

  /// The web account console is there to open.
  accountConsole,

  /// The Schuly account's picture can be changed.
  profilePicture,

  /// The Schuly account and the data it holds can be deleted.
  accountDeletion,

  /// The data the server holds can be exported.
  dataExport,
  outlookCalendar,
  documents,
  teachers,
  reports,
  absences,
}

/// The seam between the app and where school data comes from. Account mode reads what the Schuly server keeps;
/// private mode reads live from the anonymous stateless proxy and keeps nothing server side.
abstract class SchoolBackbone {
  const SchoolBackbone();

  Set<BackboneCapability> get capabilities;

  /// The linking surface behind the Schools & accounts screens: the Schuly server in account mode, this device in private mode.
  LinkingApi get linking;

  bool can(BackboneCapability capability) => capabilities.contains(capability);

  /// Fetches every section. Throws when nothing could be fetched; a section that is unavailable is null in the bundle.
  /// Null when there is nothing to fetch for (no active school, no private account).
  Future<SchoolBundle?> fetch();

  /// The linked account whose school login has to be entered again, or null while every login still works. [fetchError] is
  /// what the latest [fetch] threw, if it did; account mode asks the server for its accounts' state instead.
  Future<ReauthRequest?> reauthRequest(Object? fetchError, {LinkedAccountsController? accounts});

  /// Ends the session of this mode. Called when the server changes: private mode forgets every school, login and
  /// saved snapshot on the device; account mode signs out of Schuly.
  Future<void> signOut();

  /// The bytes of one document.
  Future<List<int>> downloadDocument(String id);

  /// Where absence reports go, or null when absences stay in Schuly only.
  Future<RemoteTarget?> absenceTarget({LinkedAccountsController? accounts});

  /// Where the official student id card comes from, or null when there is none.
  Future<RemoteTarget?> idCardTarget({MySchool? active});
}

/// The backbone of the current app mode.
class Backbone {
  const Backbone._();

  /// Notifies when the backbone in use changes (the app mode was switched).
  static Listenable get changes => AppModeService.instance;

  static SchoolBackbone get current => debugOverride ?? forMode(AppModeService.instance.mode);

  /// Test-only: replaces the backbone of the current mode.
  @visibleForTesting
  static SchoolBackbone? debugOverride;

  static SchoolBackbone forMode(AppMode mode) => mode == AppMode.private ? const PrivateBackbone() : const AccountBackbone();
}
