import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schuly/domain/my_school.dart';
import 'package:schuly/services/active_account_service.dart';
import 'package:schuly/services/app_mode_service.dart';
import 'package:schuly/services/backbone/account_backbone.dart';
import 'package:schuly/services/backbone/private_backbone.dart';
import 'package:schuly/services/backbone/remote_target.dart';
import 'package:schuly/services/backbone/school_backbone.dart';
import 'package:schuly/services/backbone/school_bundle.dart';
import 'package:schuly/services/linked_accounts_controller.dart';
import 'package:schuly/services/linking_service.dart';
import 'package:schuly/services/private_account_store.dart';
import 'package:schuly/services/private_linked_account_store.dart';
import 'package:schuly/services/reauth_request.dart';
import 'package:schuly/services/school_data_service.dart';
import 'package:schuly/services/school_data_snapshot.dart';
import 'package:schuly/services/secure_store.dart';
import 'package:schuly_api/schuly_api.dart' hide LinkingApi;
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes/fake_linking_api.dart';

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

class _ScriptedBackbone extends SchoolBackbone {
  _ScriptedBackbone({this.reauth, this.capabilities = const {BackboneCapability.crossDeviceSync}});

  /// Each entry answers one fetch: a bundle, a thrown object, or a completer to wait on.
  final List<Object?> script = [];
  int fetches = 0;
  ReauthRequest? reauth;
  Object? lastErrorSeen;

  @override
  LinkingApi get linking => FakeLinkingApi();

  /// Account-like by default: the data and its snapshot belong to the server. A device-only backbone passes none.
  @override
  final Set<BackboneCapability> capabilities;

  @override
  Future<SchoolBundle?> fetch() async {
    fetches++;
    final next = script.removeAt(0);
    if (next is Completer<SchoolBundle?>) return next.future;
    if (next is SchoolBundle?) return next;
    throw next;
  }

  @override
  Future<ReauthRequest?> reauthRequest(Object? fetchError, {LinkedAccountsController? accounts}) async {
    lastErrorSeen = fetchError;
    return isSignInFailure(fetchError) ? reauth : null;
  }

  @override
  Future<void> signOut() async {}

  @override
  Future<List<int>> downloadDocument(String id) async => const [];

  @override
  Future<RemoteTarget?> absenceTarget({LinkedAccountsController? accounts}) async => null;

  @override
  Future<RemoteTarget?> idCardTarget({MySchool? active}) async => null;
}

SchoolBundle _bundle() => const SchoolBundle(exams: [], agenda: [], absences: [], classes: [], reports: [], teachers: [], documents: []);

DioException _http(int status, [Object? body]) => DioException(requestOptions: RequestOptions(), response: Response(requestOptions: RequestOptions(), statusCode: status, data: body));

const _school = MySchool(id: 's1', name: 'School', provider: 'x');

SchoolDataSnapshot _snapshot() => const SchoolDataSnapshot(me: null, exams: [], agenda: [], absences: [], classes: [], reports: [], teachers: [], documents: []);

void main() {
  late Directory support;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    support = await Directory.systemTemp.createTemp('schuly_p5');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (call) async => support.path);
  });

  tearDownAll(() async {
    if (await support.exists()) await support.delete(recursive: true);
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SecureStore.useBackend(_MapStore());
    ActiveAccountService.instance.setSchoolsForTest(const [_school], activeId: 's1');
  });

  tearDown(() async {
    Backbone.debugOverride = null;
    final service = SchoolDataService.instance;
    service.clear();
    service.clock = DateTime.now;
    service.resumeThreshold = const Duration(minutes: 5);
    service.resumeRetryGap = const Duration(seconds: 30);
    await AppModeService.instance.setMode(AppMode.account);
    ActiveAccountService.instance.setSchoolsForTest(const []);
  });

  group('resume refresh', () {
    test('refreshes only once the data is older than the threshold', () async {
      var now = DateTime(2030, 1, 1, 8);
      final service = SchoolDataService.instance..clock = () => now;
      final backbone = _ScriptedBackbone()..script.addAll([_bundle(), _bundle(), _bundle()]);
      Backbone.debugOverride = backbone;

      await service.refresh();
      expect(backbone.fetches, 1);

      now = now.add(const Duration(minutes: 4));
      expect(await service.refreshOnResume(), isFalse);
      expect(backbone.fetches, 1);

      now = now.add(const Duration(minutes: 2));
      expect(await service.refreshOnResume(), isTrue);
      expect(backbone.fetches, 2);

      now = now.add(const Duration(minutes: 1));
      expect(await service.refreshOnResume(), isFalse);
    });

    test('never stacks on a refresh that is still running', () async {
      final service = SchoolDataService.instance..clock = () => DateTime(2030, 1, 1);
      final gate = Completer<SchoolBundle?>();
      final backbone = _ScriptedBackbone()..script.add(gate);
      Backbone.debugOverride = backbone;

      final running = service.refresh();
      expect(await service.refreshOnResume(), isFalse);
      expect(backbone.fetches, 1);

      gate.complete(_bundle());
      await running;
    });

    test('a failing refresh is not retried on every resume', () async {
      var now = DateTime(2030, 1, 1, 8);
      final service = SchoolDataService.instance..clock = () => now;
      final backbone = _ScriptedBackbone()..script.addAll([_http(500), _http(500)]);
      Backbone.debugOverride = backbone;

      expect(await service.refreshOnResume(), isTrue);
      expect(service.error, isNotNull);

      now = now.add(const Duration(seconds: 10));
      expect(await service.refreshOnResume(), isFalse);
      expect(backbone.fetches, 1);

      now = now.add(const Duration(seconds: 25));
      expect(await service.refreshOnResume(), isTrue);
      expect(backbone.fetches, 2);
    });

    test('does nothing without an active school', () async {
      ActiveAccountService.instance.setSchoolsForTest(const []);
      final backbone = _ScriptedBackbone();
      Backbone.debugOverride = backbone;

      expect(await SchoolDataService.instance.refreshOnResume(), isFalse);
      expect(backbone.fetches, 0);
    });
  });

  group('snapshot-first start', () {
    for (final mode in AppMode.values) {
      test('${mode.name} mode shows the saved snapshot while the refresh runs', () async {
        final service = SchoolDataService.instance;
        String key;
        if (mode == AppMode.private) {
          await AppModeService.instance.setMode(AppMode.private);
          final saved = await PrivateAccountStore.instance.save(const PrivateAccount(systemKey: 'sys', loginMethod: 'm', baseUrl: 'https://x', displayName: 'X', statelessBasePath: '/p'));
          ActiveAccountService.instance.setSchoolsForTest([MySchool(id: saved.id, name: 'X', provider: 'sys')], activeId: saved.id);
          key = 'private.${saved.id}';
        } else {
          SharedPreferences.setMockInitialValues({'accounts.active_id': 's1'});
          key = 'account.s1';
        }
        await SchoolDataSnapshotStore.instance.save(key, SchoolDataSnapshot(me: null, exams: [ExamDto((b) => b..id = 'e1'..name = 'Cached exam'..classAverage = 0)], agenda: const [], absences: const [], classes: const [], reports: const [], teachers: const [], documents: const []));

        await service.loadCached();
        expect(service.hasLoaded, isTrue);
        expect(service.exams.single.name, 'Cached exam');

        final gate = Completer<SchoolBundle?>();
        Backbone.debugOverride = _ScriptedBackbone(capabilities: mode == AppMode.private ? const {} : const {BackboneCapability.crossDeviceSync})..script.add(gate);
        final running = service.refresh();
        expect(service.loading, isTrue);
        expect(service.hasLoaded, isTrue, reason: 'no full-screen spinner while a snapshot is shown');
        expect(service.exams.single.name, 'Cached exam');

        gate.complete(_bundle());
        await running;
        expect(service.exams, isEmpty);
        expect(service.hasLoaded, isTrue);
      });
    }

    test('a failed background refresh keeps the snapshot on screen', () async {
      SharedPreferences.setMockInitialValues({'accounts.active_id': 's1'});
      await SchoolDataSnapshotStore.instance.save('account.s1', _snapshot());
      final service = SchoolDataService.instance;
      await service.loadCached();
      Backbone.debugOverride = _ScriptedBackbone()..script.add(_http(500));

      await service.refresh();

      expect(service.hasLoaded, isTrue);
      expect(service.error, isNotNull);
    });
  });

  group('reauth detection', () {
    test('a refused sign-in is recognised, other failures are not', () {
      expect(isSignInFailure(_http(401)), isTrue);
      expect(isSignInFailure(_http(409, {'code': 'signin_expired'})), isTrue);
      expect(isSignInFailure(_http(409, {'code': 'other'})), isFalse);
      expect(isSignInFailure(_http(500)), isFalse);
      expect(isSignInFailure(null), isFalse);
      expect(isSignInFailure(Exception('x')), isFalse);
    });

    test('private mode points at the active account after a refused sign-in', () async {
      final saved = await PrivateAccountStore.instance.save(const PrivateAccount(systemKey: 'schulnetz', loginMethod: 'm', baseUrl: 'https://x', displayName: 'Schulnetz', statelessBasePath: '/p'));
      const backbone = PrivateBackbone();

      final request = await backbone.reauthRequest(_http(401));
      expect(request!.providerId, 'schulnetz');
      expect(request.accountId, saved.id);
      expect(request.title, 'Schulnetz');

      expect(await backbone.reauthRequest(_http(500)), isNull);
      expect(await backbone.reauthRequest(null), isNull);
    });

    test('account mode points at the expired account feeding the active school', () async {
      final api = FakeLinkingApi();
      const caps = [LinkCapability(kind: schoolDataCapability, label: 'Data')];
      api.store.addAll(const [
        LinkedAccount(providerId: 'school', providerName: 'School', id: 'ok', title: 'Fine', capabilities: caps),
        LinkedAccount(providerId: 'school', providerName: 'School', id: 'old', title: 'Old', status: LinkedAccountStatus.expired, capabilities: caps),
        LinkedAccount(providerId: 'school', providerName: 'School', id: 'mail', title: 'Mail', status: LinkedAccountStatus.expired),
      ]);
      final controller = LinkedAccountsController(api: api, refreshDependents: () async {}, clearCaches: () async {});
      const backbone = AccountBackbone();

      final request = await backbone.reauthRequest(null, accounts: controller);
      expect(request!.accountId, 'old');
      expect(request.providerId, 'school');

      api.store.removeWhere((a) => a.id == 'old');
      expect(await backbone.reauthRequest(null, accounts: controller), isNull);
    });

    test('the service keeps its data, exposes the prompt and clears it after a good refresh', () async {
      final service = SchoolDataService.instance;
      const request = ReauthRequest(providerId: 'sys', accountId: 'a1', title: 'School');
      final backbone = _ScriptedBackbone(reauth: request)..script.addAll([_bundle(), _http(401), _bundle()]);
      Backbone.debugOverride = backbone;

      await service.refresh();
      expect(service.reauth, isNull);

      await service.refresh();
      expect(service.reauth, request);
      expect(service.hasLoaded, isTrue);
      expect(service.error, isNotNull);

      await service.refresh();
      expect(service.reauth, isNull);
      expect(service.error, isNull);
    });

    test('a plain network failure does not ask to sign in again', () async {
      final service = SchoolDataService.instance;
      Backbone.debugOverride = _ScriptedBackbone(reauth: const ReauthRequest(providerId: 'sys', accountId: 'a1', title: 'School'))..script.add(_http(503));

      await service.refresh();

      expect(service.reauth, isNull);
    });
  });

  group('signOut', () {
    test('private mode clears linked accounts, schools and snapshots', () async {
      await PrivateLinkedAccountStore.instance.save(const PrivateLinkedAccount(email: 'a@b.ch', sessionCookies: '[]'));
      await PrivateAccountStore.instance.save(const PrivateAccount(systemKey: 'sys', loginMethod: 'm', baseUrl: 'https://x', displayName: 'X', statelessBasePath: '/p'));
      await SchoolDataSnapshotStore.instance.save('private.x', _snapshot());
      expect(await SchoolDataSnapshotStore.instance.load('private.x'), isNotNull);

      await const PrivateBackbone().signOut();

      expect(await PrivateLinkedAccountStore.instance.list(), isEmpty);
      expect(await PrivateAccountStore.instance.list(), isEmpty);
      expect(await PrivateAccountStore.instance.load(), isNull);
      expect(await SchoolDataSnapshotStore.instance.load('private.x'), isNull);
    });
  });
}
