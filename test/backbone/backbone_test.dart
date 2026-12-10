import 'package:flutter_test/flutter_test.dart';
import 'package:schuly/domain/my_school.dart';
import 'package:schuly/domain/private_data.dart';
import 'package:schuly/services/app_mode_service.dart';
import 'package:schuly/services/backbone/account_backbone.dart';
import 'package:schuly/services/backbone/private_backbone.dart';
import 'package:schuly/services/backbone/remote_target.dart';
import 'package:schuly/services/backbone/school_backbone.dart';
import 'package:schuly/services/backbone/school_bundle.dart';
import 'package:schuly/services/linked_accounts_controller.dart';
import 'package:schuly/services/linking_service.dart';
import 'package:schuly/services/private_account_store.dart';
import 'package:schuly/services/reauth_request.dart';
import 'package:schuly/services/school_data_service.dart';
import 'package:schuly/services/scrape_proxy_client.dart';
import 'package:schuly/services/secure_store.dart';
import 'package:schuly/services/token_proxy_client.dart';
import 'package:schuly_api/schuly_api.dart' hide LinkingApi;

import '../fakes/fake_linking_api.dart';

class _MapStore implements SecureKeyValue {
  final Map<String, String> values = {};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> delete(String key) async => values.remove(key);

  @override
  Future<void> deleteAll() async => values.clear();
}

class _FakeBackbone extends SchoolBackbone {
  _FakeBackbone(this.answers);

  final List<SchoolBundle?> answers;

  @override
  LinkingApi get linking => FakeLinkingApi();

  @override
  Set<BackboneCapability> get capabilities => const {};

  @override
  Future<SchoolBundle?> fetch() async => answers.removeAt(0);

  @override
  Future<ReauthRequest?> reauthRequest(Object? fetchError, {LinkedAccountsController? accounts}) async => null;

  @override
  Future<void> signOut() async {}

  @override
  Future<List<int>> downloadDocument(String id) async => const [];

  @override
  Future<RemoteTarget?> absenceTarget({LinkedAccountsController? accounts}) async => null;

  @override
  Future<RemoteTarget?> idCardTarget({MySchool? active}) async => null;
}

const _tokenAccount = PrivateAccount(systemKey: 'schulnetz', loginMethod: 'oauth-webview', baseUrl: 'https://schulnetz.example.ch', displayName: 'X', statelessBasePath: '/api/plugins/schulware/stateless', accessToken: 'tok');

TeacherDto _teacher(String id) => TeacherDto((b) => b
  ..id = id
  ..firstName = 'A'
  ..lastName = 'B'
  ..code = id);

void main() {
  group('RemoteTarget resolution', () {
    test('account mode: the capability account and the active school account', () async {
      final api = FakeLinkingApi();
      api.store.addAll(const [
        LinkedAccount(providerId: 'school', providerName: 'School', id: 's1', title: 's1', capabilities: [LinkCapability(kind: absenceReportingCapability, label: 'Absences', basePath: '/api/plugins/x/accounts')]),
      ]);
      final controller = LinkedAccountsController(api: api, refreshDependents: () async {}, clearCaches: () async {});
      const backbone = AccountBackbone();

      final absences = await backbone.absenceTarget(accounts: controller);
      expect(absences!.absencesPath, '/api/plugins/x/accounts/s1/absences');
      expect(absences.isPrivate, isFalse);

      const school = MySchool(id: 'sc', name: 'BBB', provider: 'schulware', pluginBasePath: '/api/plugins/schulware', pluginAccountId: 'acc-1');
      final card = await backbone.idCardTarget(active: school);
      expect(card!.idCardPath, '/api/plugins/schulware/accounts/acc-1/student-id-card');
      expect(card.cacheKey, 'account:acc-1');
      expect(await backbone.idCardTarget(active: const MySchool(id: 'x', name: 'X', provider: '')), isNull);
    });

    test('private mode: the device-held token account at its catalog stateless path', () async {
      final store = _MapStore();
      SecureStore.useBackend(store);
      const backbone = PrivateBackbone();
      expect(await backbone.absenceTarget(), isNull);

      await PrivateAccountStore.instance.save(_tokenAccount);
      final absences = await backbone.absenceTarget();
      expect(absences!.isPrivate, isTrue);
      expect(absences.absencesPath, '/api/plugins/schulware/stateless/absences');
      final card = await backbone.idCardTarget();
      expect(card!.idCardPath, '/api/plugins/schulware/stateless/student-id-card');
      expect(card.cacheKey, 'private:${card.privateAccount!.id}');

      await PrivateAccountStore.instance.save(PrivateAccount(id: card.privateAccount!.id, systemKey: 's', loginMethod: 'm', baseUrl: 'https://x', displayName: 'X', statelessBasePath: '/p'));
      expect(await backbone.idCardTarget(), isNull);
    });

    test('the backbone follows the app mode', () {
      expect(Backbone.forMode(AppMode.account), isA<AccountBackbone>());
      expect(Backbone.forMode(AppMode.private), isA<PrivateBackbone>());
      expect(const AccountBackbone().can(BackboneCapability.push), isTrue);
      expect(const PrivateBackbone().can(BackboneCapability.push), isFalse);
    });
  });

  group('PrivateBackbone bundles', () {
    test('a failed section is unavailable, an unoffered one is empty', () {
      final bundle = PrivateBackbone.fromToken(const TokenPrivateData(userInfo: null, grades: [], exams: [], absences: [], agenda: [], failed: {'absences'}));

      expect(bundle.absences, isNull);
      expect(bundle.meAvailable, isFalse);
      expect(bundle.agenda, isNotNull);
      expect(bundle.reports, isEmpty);
      expect(bundle.documents, isEmpty);
      expect(bundle.complete, isFalse);
    });

    test('reports and documents are mapped when the system serves them', () {
      final bundle = PrivateBackbone.fromToken(const TokenPrivateData(userInfo: null, grades: [], exams: [], absences: [], agenda: [], reports: [PrivateSemesterReport(id: 'r', className: '4a')], documents: [PrivateDocument(id: 'd', title: 'Zeugnis')]));

      expect(bundle.reports!.single.className, '4a');
      expect(bundle.documents!.single.title, 'Zeugnis');
      expect(bundle.complete, isTrue);
    });

    test('a failed documents fetch keeps them unavailable and incomplete', () {
      final bundle = PrivateBackbone.fromToken(const TokenPrivateData(userInfo: null, grades: [], exams: [], absences: [], agenda: [], failed: {'documents'}));

      expect(bundle.documents, isNull);
      expect(bundle.complete, isFalse);
    });

    test('scrape answers are complete and carry teachers from the agenda', () {
      final bundle = PrivateBackbone.fromScrape(const ScrapeData(agenda: [PrivateAgendaEvent(id: 'e', title: 'Maths', startDate: '2030-01-01T08:00:00Z', teachers: [PrivateTeacher(code: 'MUE', lastName: 'Mueller')])]));

      expect(bundle.teachers!.single.code, 'MUE');
      expect(bundle.complete, isTrue);
    });
  });

  group('SchoolDataService refresh', () {
    tearDown(() {
      Backbone.debugOverride = null;
      SchoolDataService.instance.clear();
    });

    test('a partial refresh keeps the teachers and documents it could not fetch', () async {
      final service = SchoolDataService.instance..clear();
      final full = SchoolBundle(exams: const [], agenda: const [], absences: const [], classes: const [], reports: const [], teachers: [_teacher('t1')], documents: const []);
      const partial = SchoolBundle(exams: [], agenda: [], absences: [], classes: [], complete: false);
      Backbone.debugOverride = _FakeBackbone([full, partial]);

      await service.refresh();
      expect(service.teachers.map((t) => t.id), ['t1']);

      await service.refresh();
      expect(service.teachers.map((t) => t.id), ['t1']);
      expect(service.hasLoaded, isTrue);
    });

    test('a refresh with nothing to fetch for empties the data', () async {
      final service = SchoolDataService.instance..clear();
      Backbone.debugOverride = _FakeBackbone([SchoolBundle(exams: const [], agenda: const [], absences: const [], classes: const [], reports: const [], teachers: [_teacher('t1')], documents: const []), null]);

      await service.refresh();
      await service.refresh();

      expect(service.teachers, isEmpty);
      expect(service.hasLoaded, isTrue);
    });
  });
}
