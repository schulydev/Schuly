import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:schuly/domain/school_system.dart';
import 'package:schuly/l10n/app_localizations.dart';
import 'package:schuly/services/active_account_service.dart';
import 'package:schuly/services/app_mode_service.dart';
import 'package:schuly/services/backbone/private_backbone.dart';
import 'package:schuly/services/linked_accounts_controller.dart';
import 'package:schuly/services/linking_service.dart';
import 'package:schuly/services/private_account_store.dart';
import 'package:schuly/services/private_link_service.dart';
import 'package:schuly/services/private_linked_account_store.dart';
import 'package:schuly/services/private_linking_api.dart';
import 'package:schuly/services/scrape_proxy_client.dart';
import 'package:schuly/services/secure_store.dart';
import 'package:schuly/services/token_proxy_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

/// Answers by path: a status and a JSON body per route.
class _Server implements HttpClientAdapter {
  final Map<String, (int, Object?)> routes = {};
  final List<String> requested = [];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requested.add(options.path);
    final (status, body) = routes[options.path] ?? (404, {'message': 'no route'});
    return ResponseBody.fromString(jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

SchoolSystem _system(String key, String strategy, List<Map<String, dynamic>> fields, {String? loginMethodPath}) => SchoolSystem.fromJson({
      'key': key,
      'displayName': key,
      'loginMethod': 'credentials',
      'privateAuthStrategy': strategy,
      'statelessBasePath': '/stateless/$key',
      'loginMethodPath': ?loginMethodPath,
      'loginFields': fields,
    });

void main() {
  late _MapStore store;
  late _Server server;
  late PrivateLinkingApi api;

  final token = _system('tok', 'token', [
    {'key': 'baseUrl', 'label': 'URL', 'type': 'url'},
    {'key': 'email', 'label': 'Email', 'type': 'text'},
    {'key': 'password', 'label': 'Password', 'type': 'password'},
    {'key': 'totp', 'label': 'Code', 'type': 'totp', 'required': false},
  ]);
  final scrape = _system('scr', 'scrape', [
    {'key': 'username', 'label': 'User', 'type': 'text'},
    {'key': 'password', 'label': 'Password', 'type': 'password'},
  ]);
  final browser = _system('web', 'token', [
    {'key': 'baseUrl', 'label': 'URL', 'type': 'url'},
    {'key': 'email', 'label': 'Email', 'type': 'text', 'replacedByLinkedAccount': true},
    {'key': 'password', 'label': 'Password', 'type': 'password', 'replacedByLinkedAccount': true},
  ], loginMethodPath: '/stateless/web/login-method');
  final noPath = SchoolSystem.fromJson({'key': 'nopath', 'displayName': 'x', 'loginMethod': 'credentials'});

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    store = _MapStore();
    SecureStore.useBackend(store);
    server = _Server();
    final dio = Dio(BaseOptions(baseUrl: 'https://backend.example'))..httpClientAdapter = server;
    api = PrivateLinkingApi(
      systems: () async => [token, scrape, browser, noPath],
      token: TokenProxyClient.withDio(dio),
      scrape: ScrapeProxyClient.withDio(dio),
      links: PrivateLinkService.withDio(dio),
      dio: dio,
      strings: () => lookupAppLocalizations(const Locale('en')),
    );
  });

  group('step synthesis', () {
    test('the catalog systems that have a stateless path are the providers', () async {
      final providers = await api.providers();
      expect(providers.map((p) => p.id), ['tok', 'scr', 'web']);
    });

    test('a token system is one form with the catalog fields, a secret password and a seed field', () async {
      await api.providers();
      final session = await api.start('tok');
      expect(session.step.kind, LinkStepKind.form);
      expect(session.step.fields.map((f) => f.key), ['baseUrl', 'email', 'password', 'totp']);
      expect(session.step.fields.map((f) => f.type), [LinkFieldType.url, LinkFieldType.email, LinkFieldType.password, LinkFieldType.totpSecret]);
      expect(session.step.fields[2].secret, isTrue);
      expect(session.step.fields[3].required, isFalse);
    });

    test('a scrape system is one form with its own fields', () async {
      await api.providers();
      final session = await api.start('scr');
      expect(session.step.fields.map((f) => f.key), ['username', 'password']);
    });

    test('a browser school asks for the school first, then sends the person to its own sign-in page', () async {
      await api.providers();
      server.routes['/stateless/web/login-method'] = (200, {'browserLoginPath': '/stateless/web/browser/start'});
      server.routes['/stateless/web/browser/start'] = (200, {'authUrl': 'https://school.example/login', 'callbackUrl': 'https://app.example/cb', 'state': 'st', 'context': 'ctx', 'completePath': '/stateless/web/browser/complete'});
      server.routes['/stateless/web/browser/complete'] = (200, {'success': true, 'accessToken': 'a', 'refreshToken': 'r', 'contextState': {'k': 1}});

      final start = await api.start('web');
      expect(start.step.id, 'details');
      expect(start.step.fields.map((f) => f.key), ['baseUrl']);

      final redirect = await api.submit(start.sessionId, 'details', {'baseUrl': 'https://school.example'});
      expect(redirect.step.kind, LinkStepKind.redirect);
      expect(redirect.step.redirect!.capture, isTrue);
      expect(redirect.step.redirect!.url, 'https://school.example/login');
      expect(redirect.step.redirect!.callbackPrefix, 'https://app.example/cb');

      await expectLater(api.submit(start.sessionId, 'browser', {'callbackUrl': 'https://app.example/cb?state=other'}), throwsA(isA<LinkingException>()));
      expect(await PrivateAccountStore.instance.list(), isEmpty);

      final done = await api.submit(start.sessionId, 'browser', {'callbackUrl': 'https://app.example/cb?code=1&state=st'});
      expect(done.step.kind, LinkStepKind.done);
      final saved = (await PrivateAccountStore.instance.list()).single;
      expect(saved.accessToken, 'a');
      expect(done.step.doneAccountId, saved.id);
    });

    test('a school that signs in with a linked account lists the accounts and offers to link a new one', () async {
      await api.providers();
      server.routes['/stateless/web/login-method'] = (200, {'linkedProvider': 'ms'});
      await PrivateLinkedAccountStore.instance.save(const PrivateLinkedAccount(email: 'a@b.ch', sessionCookies: '[]', provider: 'ms'));
      await PrivateLinkedAccountStore.instance.save(const PrivateLinkedAccount(email: 'other@b.ch', sessionCookies: '[]', provider: 'elsewhere'));

      final start = await api.start('web');
      final select = await api.submit(start.sessionId, 'details', {'baseUrl': 'https://school.example'});
      expect(select.step.kind, LinkStepKind.select);
      expect(select.step.options.map((o) => o.label).first, 'a@b.ch');
      expect(select.step.options.where((o) => o.linkProviderId == 'ms'), hasLength(1));
      expect(select.step.options.map((o) => o.value), isNot(contains('other@b.ch')));
    });

    test('a linked provider links through the stateless endpoints and is kept on the device', () async {
      await api.providers();
      server.routes['/api/plugins/ms/stateless/link/start'] = (200, {'authorizeUrl': 'https://login.example/auth', 'redirectUri': 'https://login.example/done', 'codeVerifier': 'v'});
      server.routes['/api/plugins/ms/stateless/link/complete'] = (200, {'status': 'complete', 'email': 'a@b.ch', 'displayName': 'A'});

      final start = await api.start('ms');
      expect(start.step.kind, LinkStepKind.redirect);
      expect(start.step.redirect!.callbackPrefix, 'https://login.example/done');
      expect(start.step.redirect!.captureCookieDomains, privateCaptureCookieHosts);

      final done = await api.submit(start.sessionId, 'link', {'callbackUrl': 'https://login.example/done?code=c', 'cookies': jsonEncode([{'domain': 'login.microsoftonline.com', 'name': 'n', 'path': '/', 'value': 'v'}])});
      expect(done.step.kind, LinkStepKind.done);
      final linked = await PrivateLinkedAccountStore.instance.get('a@b.ch');
      expect(linked!.provider, 'ms');
      final account = (await api.accounts()).single;
      expect(account.providerId, 'ms');
      expect(account.providerName, isNot('ms'), reason: 'a raw provider id is never shown');
    });
  });

  group('signing in', () {
    test('a token login is saved and listed', () async {
      await api.providers();
      server.routes['/stateless/tok/login'] = (200, {'success': true, 'accessToken': 'a', 'refreshToken': 'r', 'contextState': {'k': 1}});
      final start = await api.start('tok');
      final done = await api.submit(start.sessionId, 'credentials', {'baseUrl': 'https://s.example', 'email': 'me@s.example', 'password': 'pw'});
      expect(done.step.kind, LinkStepKind.done);
      final accounts = await api.accounts();
      expect(accounts.single.title, 'me@s.example');
      expect(accounts.single.id, done.step.doneAccountId);
    });

    test('a refused token login is not saved', () async {
      await api.providers();
      server.routes['/stateless/tok/login'] = (200, {'success': false, 'message': 'Wrong password'});
      final start = await api.start('tok');
      await expectLater(api.submit(start.sessionId, 'credentials', {'baseUrl': 'https://s.example', 'email': 'me', 'password': 'x'}), throwsA(isA<LinkingException>().having((e) => e.message, 'message', 'Wrong password')));
      expect(await PrivateAccountStore.instance.list(), isEmpty);
    });

    test('a scrape login is checked by fetching the data once', () async {
      await api.providers();
      server.routes['/stateless/scr/data'] = (200, {'userInfo': {'firstName': 'Ada'}, 'grades': []});
      final start = await api.start('scr');
      final done = await api.submit(start.sessionId, 'credentials', {'username': 'ada', 'password': 'pw'});
      expect(done.step.kind, LinkStepKind.done);
      expect((await PrivateAccountStore.instance.list()).single.username, 'ada');
    });

    test('a scrape login that gets no user info or a refusal is not saved', () async {
      await api.providers();
      server.routes['/stateless/scr/data'] = (200, {'grades': []});
      var start = await api.start('scr');
      await expectLater(api.submit(start.sessionId, 'credentials', {'username': 'ada', 'password': 'bad'}), throwsA(isA<LinkingException>()));

      server.routes['/stateless/scr/data'] = (401, {'message': 'no'});
      start = await api.start('scr');
      await expectLater(api.submit(start.sessionId, 'credentials', {'username': 'ada', 'password': 'bad'}), throwsA(isA<LinkingException>()));
      expect(await PrivateAccountStore.instance.list(), isEmpty);
    });
  });

  group('the account store', () {
    PrivateAccount account(String name, {String id = ''}) => PrivateAccount(id: id, systemKey: 's', loginMethod: 'm', baseUrl: 'https://$name.example', displayName: name, statelessBasePath: '/stateless/$name', accessToken: 't-$name');

    test('the old single-account key is read once and rewritten in the new format', () async {
      store.values['private.account'] = jsonEncode(account('old').toJson());

      final loaded = await PrivateAccountStore.instance.load();
      expect(loaded!.displayName, 'old');
      expect(loaded.id, isNotEmpty);
      expect(store.values.containsKey('private.account'), isFalse);
      expect(store.values.containsKey('private.accounts'), isTrue);
      expect((await PrivateAccountStore.instance.list()).single.id, loaded.id);
    });

    test('switching the active account drives the private backbone and the school list', () async {
      final first = await PrivateAccountStore.instance.save(account('one'));
      final second = await PrivateAccountStore.instance.save(account('two'));
      expect((await PrivateAccountStore.instance.load())!.id, first.id);

      await AppModeService.instance.setMode(AppMode.private);
      final service = ActiveAccountService.forTest();
      await service.refresh();
      expect(service.schools.map((s) => s.name), ['one', 'two']);
      expect(service.active!.id, first.id);

      await service.setActive(second.id);
      expect(service.active!.id, second.id);
      expect((await const PrivateBackbone().absenceTarget())!.root, '/stateless/two');
      await service.setActive(first.id);
      expect((await const PrivateBackbone().absenceTarget())!.root, '/stateless/one');
      await AppModeService.instance.setMode(AppMode.account);
    });

    test('a saved account keeps its id, so a refresh does not add a second one', () async {
      final saved = await PrivateAccountStore.instance.save(account('one'));
      await PrivateAccountStore.instance.save(PrivateAccount(id: saved.id, systemKey: 's', loginMethod: 'm', baseUrl: 'https://one.example', displayName: 'one', statelessBasePath: '/stateless/one', accessToken: 'rotated'));
      final all = await PrivateAccountStore.instance.list();
      expect(all, hasLength(1));
      expect(all.single.accessToken, 'rotated');
    });
  });

  group('unlinking', () {
    test('removes the account, hands the active one to the next, and empties the store with the last', () async {
      final first = await PrivateAccountStore.instance.save(const PrivateAccount(systemKey: 's', loginMethod: 'm', baseUrl: 'a', displayName: 'one', statelessBasePath: '/p1'));
      final second = await PrivateAccountStore.instance.save(const PrivateAccount(systemKey: 's', loginMethod: 'm', baseUrl: 'b', displayName: 'two', statelessBasePath: '/p2'));

      final controller = LinkedAccountsController(api: api, refreshDependents: () async {}, clearCaches: () async {});
      await controller.load();
      expect(controller.accounts, hasLength(2));

      await controller.unlink(controller.accounts.firstWhere((a) => a.id == first.id));
      expect(controller.accounts.map((a) => a.id), [second.id]);
      expect((await PrivateAccountStore.instance.load())!.id, second.id);

      await controller.unlink(controller.accounts.single);
      expect(await PrivateAccountStore.instance.load(), isNull);
      expect(store.values.containsKey('private.accounts'), isFalse);
    });

    test('a linked account is removed from its own store', () async {
      await PrivateLinkedAccountStore.instance.save(const PrivateLinkedAccount(email: 'a@b.ch', sessionCookies: '[]', provider: 'ms'));
      await api.unlink('ms', 'a@b.ch');
      expect(await PrivateLinkedAccountStore.instance.list(), isEmpty);
    });
  });
}
