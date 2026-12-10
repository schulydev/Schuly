import 'package:schuly/domain/my_school.dart';
import 'package:schuly/services/backbone/remote_target.dart';
import 'package:schuly/services/backbone/school_backbone.dart';
import 'package:schuly/services/backbone/school_bundle.dart';
import 'package:schuly/services/linked_accounts_controller.dart';
import 'package:schuly/services/linking_service.dart';
import 'package:schuly/services/reauth_request.dart';

/// A backbone that offers exactly [capabilities], so a test can check what a screen shows for them without the app mode.
class FakeBackbone extends SchoolBackbone {
  const FakeBackbone(this.capabilities);

  @override
  final Set<BackboneCapability> capabilities;

  @override
  LinkingApi get linking => throw UnimplementedError();

  @override
  Future<SchoolBundle?> fetch() async => null;

  @override
  Future<ReauthRequest?> reauthRequest(
    Object? fetchError, {
    LinkedAccountsController? accounts,
  }) async => null;

  @override
  Future<void> signOut() async {}

  @override
  Future<List<int>> downloadDocument(String id) async => const [];

  @override
  Future<RemoteTarget?> absenceTarget({
    LinkedAccountsController? accounts,
  }) async => null;

  @override
  Future<RemoteTarget?> idCardTarget({MySchool? active}) async => null;
}
