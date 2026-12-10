import '../private_account_store.dart';

/// Where requests for one school connection go, in either app mode: the connected plugin account (account mode)
/// or the device-held school account at its catalog stateless path (private mode). Features add their own segment.
class RemoteTarget {
  /// Account mode: [basePath] is the account collection path ("/api/plugins/x/accounts") and [accountId] the account in it.
  const RemoteTarget.account({required String basePath, required String accountId})
      : root = '$basePath/$accountId',
        privateAccount = null,
        cacheKey = 'account:$accountId';

  /// Private mode: the root is the system's stateless path from the catalog.
  RemoteTarget.private(PrivateAccount account)
      : root = account.statelessBasePath,
        privateAccount = account,
        cacheKey = 'private:${account.id.isEmpty ? account.baseUrl : account.id}';

  /// Path every feature route hangs off, relative to the backend.
  final String root;

  /// Set in private mode only.
  final PrivateAccount? privateAccount;

  /// One offline copy per connection.
  final String cacheKey;

  bool get isPrivate => privateAccount != null;

  String path(String segment) => '$root/$segment';

  /// Path of the absences collection.
  String get absencesPath => path('absences');

  /// Path of the official student id card.
  String get idCardPath => path('student-id-card');
}
