import 'package:flutter/foundation.dart' show visibleForTesting;

import '../../domain/my_school.dart';
import '../linked_accounts_controller.dart';
import '../linking_service.dart';
import '../private_linked_account_store.dart';
import '../private_linking_api.dart';
import '../reauth_request.dart';
import '../school_data_service.dart';
import '../private_account_store.dart';
import '../private_data_adapter.dart';
import '../scrape_proxy_client.dart';
import '../token_proxy_client.dart';
import 'remote_target.dart';
import 'school_backbone.dart';
import 'school_bundle.dart';

/// Private mode: no Schuly account. Data is read live through the anonymous stateless proxy with the credentials
/// held on the device, and nothing is stored server side. Reports, documents and teachers appear where the school
/// system's stateless routes offer them.
class PrivateBackbone extends SchoolBackbone {
  const PrivateBackbone();

  @override
  LinkingApi get linking => PrivateLinkingApi.instance;

  @override
  Set<BackboneCapability> get capabilities => const {BackboneCapability.documents, BackboneCapability.teachers, BackboneCapability.reports, BackboneCapability.absences};

  @override
  Future<SchoolBundle?> fetch() async {
    final account = await PrivateAccountStore.instance.load();
    if (account == null) return null;
    if (account.accessToken != null) return fromToken(await TokenProxyClient.instance.fetchAll(account));
    return fromScrape(await ScrapeProxyClient.instance.data(account));
  }

  /// A section that failed is null (the caller keeps what it had); one the system does not offer is empty.
  @visibleForTesting
  static SchoolBundle fromToken(TokenPrivateData d) {
    bool failed(Iterable<String> names) => names.any(d.failed.contains);
    final meOk = !failed(const ['userInfo', 'grades', 'absences', 'exams']);
    final examsOk = !failed(const ['exams', 'grades']);
    final agendaOk = !failed(const ['agenda']);
    return SchoolBundle(
      me: meOk ? PrivateDataAdapter.schoolUser(d.userInfo, d.grades, d.absences, d.exams) : null,
      meAvailable: meOk,
      exams: examsOk ? PrivateDataAdapter.exams(d.exams, d.grades) : null,
      agenda: agendaOk ? PrivateDataAdapter.agenda(d.agenda, exams: d.exams, grades: d.grades) : null,
      absences: failed(const ['absences']) ? null : PrivateDataAdapter.absencesList(d.absences),
      classes: examsOk ? PrivateDataAdapter.classes(d.grades, d.exams) : null,
      teachers: agendaOk ? PrivateDataAdapter.teachers(d.agenda) : null,
      reports: failed(const ['reports']) ? null : PrivateDataAdapter.semesterReports(d.reports ?? const []),
      documents: failed(const ['documents']) ? null : PrivateDataAdapter.documents(d.documents ?? const []),
      complete: d.failed.isEmpty,
    );
  }

  /// The scrape answer has no absences, reports or documents; those are empty and marked as not offered.
  @visibleForTesting
  static SchoolBundle fromScrape(ScrapeData d) => SchoolBundle(
        me: PrivateDataAdapter.schoolUser(d.userInfo, d.grades, const [], d.exams),
        exams: PrivateDataAdapter.exams(d.exams, d.grades),
        agenda: PrivateDataAdapter.agenda(d.agenda, exams: d.exams, grades: d.grades),
        absences: const [],
        classes: PrivateDataAdapter.classes(d.grades, d.exams),
        teachers: PrivateDataAdapter.teachers(d.agenda),
        reports: const [],
        documents: const [],
        notOffered: const {BundleSection.absences, BundleSection.reports, BundleSection.documents},
      );

  /// A refused login (token mode: 401 even after the refresh and credential relogin failed; scrape: the credentials were
  /// rejected) points at the active school's device-held account.
  @override
  Future<ReauthRequest?> reauthRequest(Object? fetchError, {LinkedAccountsController? accounts}) async {
    if (!isSignInFailure(fetchError)) return null;
    final account = await PrivateAccountStore.instance.load();
    if (account == null) return null;
    return ReauthRequest(providerId: account.systemKey, accountId: account.id, title: account.displayName);
  }

  /// Forgets every school, login and saved snapshot kept on this device.
  @override
  Future<void> signOut() async {
    await PrivateLinkedAccountStore.instance.clear();
    await PrivateAccountStore.instance.clear();
    await SchoolDataService.instance.clearCache();
  }

  @override
  Future<List<int>> downloadDocument(String id) async {
    final account = await PrivateAccountStore.instance.load();
    if (account == null || account.accessToken == null) throw Exception('Documents are not available without a school sign-in.');
    return TokenProxyClient.instance.downloadDocument(account, id);
  }

  /// The device-held token account; the endpoints answer 404 when the school cannot take reports, which the page treats as "not available".
  @override
  Future<RemoteTarget?> absenceTarget({LinkedAccountsController? accounts}) => _target();

  @override
  Future<RemoteTarget?> idCardTarget({MySchool? active}) => _target();

  Future<RemoteTarget?> _target() async {
    final account = await PrivateAccountStore.instance.load();
    if (account == null || account.accessToken == null || account.statelessBasePath.isEmpty) return null;
    return RemoteTarget.private(account);
  }
}
