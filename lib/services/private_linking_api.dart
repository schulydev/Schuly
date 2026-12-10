import 'dart:convert';
import 'dart:ui' show Locale, PlatformDispatcher;

import 'package:dio/dio.dart';

import '../domain/school_system.dart';
import '../l10n/app_localizations.dart';
import 'api_error.dart';
import 'backend_dio.dart';
import 'browser_sign_in_result.dart';
import 'linking_service.dart';
import 'private_account_store.dart';
import 'private_link_service.dart';
import 'private_linked_account_store.dart';
import 'school_systems_service.dart';
import 'scrape_proxy_client.dart';
import 'token_proxy_client.dart';
import 'totp_service.dart';

/// Private mode's [LinkingApi]: the same providers, steps and fields as account mode, built on the device from the
/// anonymous school-systems catalog. Nothing is stored server side: the school login goes to the device keystore after the
/// anonymous stateless proxy accepted it, and a linked account (an identity the school signs in with) keeps its session there too.
///
/// A provider id that is a catalog system starts that system's login; any other id is a linked provider, linked through
/// the stateless link endpoints.
class PrivateLinkingApi implements LinkingApi {
  PrivateLinkingApi({Future<List<SchoolSystem>> Function()? systems, TokenProxyClient? token, ScrapeProxyClient? scrape, PrivateLinkService? links, Dio? dio, AppLocalizations Function()? strings})
      : _systems = systems ?? SchoolSystemsService.fetch,
        _token = token ?? TokenProxyClient.instance,
        _scrape = scrape ?? ScrapeProxyClient.instance,
        _links = links ?? PrivateLinkService.instance,
        _dio = dio ?? backendDio(connectTimeout: const Duration(seconds: 10), receiveTimeout: const Duration(seconds: 30)),
        _strings = strings ?? _deviceStrings;

  static final PrivateLinkingApi instance = PrivateLinkingApi();

  final Future<List<SchoolSystem>> Function() _systems;
  final TokenProxyClient _token;
  final ScrapeProxyClient _scrape;
  final PrivateLinkService _links;
  final Dio _dio;
  final AppLocalizations Function() _strings;

  final Map<String, _Session> _sessions = {};
  List<SchoolSystem> _catalog = const [];
  int _next = 0;

  static AppLocalizations _deviceStrings() {
    try {
      return lookupAppLocalizations(PlatformDispatcher.instance.locale);
    } catch (_) {
      return lookupAppLocalizations(const Locale('en'));
    }
  }

  /// Systems the stateless proxy can sign in to.
  static bool _isPrivate(SchoolSystem s) => s.statelessBasePath?.isNotEmpty == true;

  Future<List<SchoolSystem>> _loadCatalog() async => _catalog = (await _systems()).where(_isPrivate).toList();

  SchoolSystem? _system(String key) {
    for (final s in _catalog) {
      if (s.key == key) return s;
    }
    return null;
  }

  @override
  Future<List<LinkProvider>> providers({String platform = 'mobile'}) async {
    try {
      final systems = await _loadCatalog();
      return [for (final s in systems) LinkProvider(id: s.key, displayName: s.displayName, svgUrl: s.logoUrl, sortOrder: s.sortOrder)];
    } on DioException catch (e) {
      throw LinkingException(ApiError.describe(e));
    }
  }

  @override
  Future<List<LinkedAccount>> accounts() async {
    final t = _strings();
    final school = await PrivateAccountStore.instance.list();
    final linked = await PrivateLinkedAccountStore.instance.list();
    return [
      for (final a in school)
        LinkedAccount(providerId: a.systemKey, providerName: a.displayName, id: a.id, title: a.username?.isNotEmpty == true ? a.username! : a.displayName, detail: a.baseUrl.isEmpty ? null : a.baseUrl, canReauth: true),
      for (final l in linked) LinkedAccount(providerId: l.provider ?? 'linked', providerName: l.provider ?? t.privateLinkLinkedGroup, id: l.id, title: l.email, detail: l.displayName),
    ];
  }

  @override
  Future<LinkSession> start(String providerId, {String? flowId, String? reauthAccountId}) async {
    final t = _strings();
    try {
      if (_catalog.isEmpty) await _loadCatalog();
      final system = _system(providerId);
      final session = _Session('p${_next++}', providerId, system: system, reauthId: reauthAccountId);
      _sessions[session.id] = session;
      if (system == null) {
        await _startLink(session);
      } else {
        final previous = reauthAccountId == null ? null : await _stored(reauthAccountId);
        session.step = _firstStep(system, previous);
      }
      return session.view();
    } on LinkingException {
      rethrow;
    } on DioException catch (e) {
      throw LinkingException(ApiError.describe(e));
    } catch (e) {
      throw LinkingException(_say(e, t.privateLinkSignInFailed));
    }
  }

  Future<PrivateAccount?> _stored(String id) async {
    for (final a in await PrivateAccountStore.instance.list()) {
      if (a.id == id) return a;
    }
    return null;
  }

  // Steps

  /// The first form. A system that can answer how a school signs in asks for the school first (the fields a linked or
  /// browser sign-in replaces come after); any other system asks for everything at once.
  LinkStep _firstStep(SchoolSystem system, PrivateAccount? previous) {
    final t = _strings();
    final split = system.loginMethodPath != null && system.loginFields.any((f) => f.replacedByLinkedAccount);
    final fields = [for (final f in system.loginFields) if (!split || !f.replacedByLinkedAccount) _field(f, previous)];
    return LinkStep(id: split ? 'details' : 'credentials', kind: LinkStepKind.form, title: system.displayName, description: t.privateLinkFormNote, fields: fields, submitLabel: split ? null : t.privateLinkConnect);
  }

  LinkStep _credentialsStep(SchoolSystem system, {String? error}) {
    final t = _strings();
    return LinkStep(id: 'credentials', kind: LinkStepKind.form, title: system.displayName, description: t.privateLinkFormNote, fields: [for (final f in system.loginFields) if (f.replacedByLinkedAccount) _field(f, null)], submitLabel: t.privateLinkConnect, error: error);
  }

  static LinkField _field(SchoolSystemLoginField f, PrivateAccount? previous) {
    final key = f.key.toLowerCase();
    final type = f.type == 'totp' || key == 'totp'
        ? LinkFieldType.totpSecret
        : f.type == 'password' || key == 'password'
            ? LinkFieldType.password
            : f.type == 'email' || key == 'email'
                ? LinkFieldType.email
                : f.type == 'url' || key == 'baseurl'
                    ? LinkFieldType.url
                    : LinkFieldType.text;
    final remembered = switch (key) {
      'baseurl' => previous?.baseUrl,
      'email' || 'username' => previous?.username,
      _ => null,
    };
    return LinkField(
      key: f.key,
      label: f.label,
      type: type,
      placeholder: f.placeholder,
      defaultValue: remembered?.isNotEmpty == true ? remembered : f.defaultValue,
      required: f.required,
      secret: type == LinkFieldType.password,
      options: [for (final s in f.suggestions) LinkOption(value: s.value, label: s.label)],
      allowCustom: f.suggestions.isNotEmpty,
    );
  }

  @override
  Future<LinkSession> submit(String sessionId, String stepId, Map<String, String> values, {String? action}) async {
    final session = _sessions[sessionId];
    if (session == null) throw LinkingException(_strings().privateLinkSessionGone);
    final t = _strings();
    try {
      if (session.system == null) return await _submitLink(session, values);
      return await _submitSystem(session, stepId, values, action);
    } on LinkingException {
      rethrow;
    } on DioException catch (e) {
      throw LinkingException(ApiError.describe(e));
    } catch (e) {
      throw LinkingException(_say(e, t.privateLinkSignInFailed));
    }
  }

  String _say(Object e, String fallback) {
    final text = e is StateError ? e.message : e.toString();
    return text.trim().isEmpty ? fallback : text;
  }

  Future<LinkSession> _submitSystem(_Session session, String stepId, Map<String, String> values, String? action) async {
    final system = session.system!;
    if (stepId == 'account') {
      if (action == 'refresh') {
        session.step = await _accountStep(session);
        return session.view();
      }
      return _finish(session, await _connectLinked(session, values['value'] ?? ''));
    }
    session.values.addAll(values);
    if (stepId == 'details') {
      final method = await _loginMethod(system, session.values['baseUrl'] ?? '');
      if (method.linkedProvider != null) {
        session.linkedProvider = method.linkedProvider;
        session.step = await _accountStep(session);
      } else if (method.browserLoginPath != null) {
        session.step = await _browserStep(session, method.browserLoginPath!);
      } else {
        session.step = _credentialsStep(system);
      }
      return session.view();
    }
    if (stepId == 'browser') return _finish(session, await _completeBrowser(session, values));
    final account = system.privateAuthStrategy == 'token' ? await _loginToken(session) : await _loginScrape(session);
    return _finish(session, account);
  }

  Future<({String? linkedProvider, String? browserLoginPath})> _loginMethod(SchoolSystem system, String baseUrl) async {
    final path = system.loginMethodPath;
    if (path == null) return (linkedProvider: null, browserLoginPath: null);
    try {
      final res = await _dio.get<Map<String, dynamic>>(path, queryParameters: {'baseUrl': baseUrl});
      return (linkedProvider: res.data?['linkedProvider'] as String?, browserLoginPath: res.data?['browserLoginPath'] as String?);
    } on DioException {
      // A school that cannot answer is asked for the plain credentials.
      return (linkedProvider: null, browserLoginPath: null);
    }
  }

  Future<LinkStep> _accountStep(_Session session) async {
    final t = _strings();
    final provider = session.linkedProvider!;
    final accounts = [for (final l in await PrivateLinkedAccountStore.instance.list()) if (l.provider == null || l.provider == provider) l];
    return LinkStep(
      id: 'account',
      kind: LinkStepKind.select,
      title: t.privateLinkChooseTitle,
      description: t.privateLinkChooseBody,
      options: [
        for (final l in accounts) LinkOption(value: l.id, label: l.email, detail: l.displayName),
        LinkOption(value: 'new', label: t.privateLinkLinkNew, linkProviderId: provider),
      ],
    );
  }

  Future<LinkStep> _browserStep(_Session session, String path) async {
    final t = _strings();
    final res = await _dio.post<Map<String, dynamic>>(path, data: {'baseUrl': session.values['baseUrl'] ?? ''});
    final start = res.data ?? const {};
    session.browser = (state: start['state'] as String? ?? '', context: start['context'] as String? ?? '', completePath: start['completePath'] as String?);
    return LinkStep(
      id: 'browser',
      kind: LinkStepKind.redirect,
      title: t.privateLinkBrowserTitle,
      description: t.privateLinkBrowserBody,
      redirect: LinkRedirect(url: start['authUrl'] as String, capture: true, callbackPrefix: start['callbackUrl'] as String),
    );
  }

  Future<PrivateAccount> _completeBrowser(_Session session, Map<String, String> values) async {
    final t = _strings();
    final system = session.system!;
    final browser = session.browser;
    final callback = values['callbackUrl'] ?? '';
    if (browser == null || browser.completePath == null || Uri.tryParse(callback)?.queryParameters['state'] != browser.state) throw LinkingException(t.privateLinkSignInFailed);
    final baseUrl = session.values['baseUrl'] ?? '';
    final res = await _token.completeBrowser(completePath: browser.completePath!, baseUrl: baseUrl, sign: BrowserSignInResult(callbackUrl: callback, context: browser.context, completePath: browser.completePath));
    if (!res.success || res.accessToken == null) throw LinkingException(res.message ?? t.privateLinkSignInFailed);
    return _save(session, PrivateAccount(systemKey: system.key, loginMethod: system.loginMethod, baseUrl: baseUrl, displayName: system.displayName, statelessBasePath: system.statelessBasePath!, accessToken: res.accessToken, refreshToken: res.refreshToken, contextState: res.contextState));
  }

  Future<PrivateAccount> _connectLinked(_Session session, String linkedId) async {
    final t = _strings();
    final system = session.system!;
    final link = await PrivateLinkedAccountStore.instance.get(linkedId);
    if (link == null) throw LinkingException(t.privateLinkChooseTitle);
    final baseUrl = session.values['baseUrl'] ?? '';
    final res = await _token.refresh(basePath: system.statelessBasePath!, baseUrl: baseUrl, userAgent: '', contextState: link.sessionCookies);
    if (!res.success || res.accessToken == null) throw LinkingException(t.privateLinkLinkedExpired);
    if (res.contextState != null) await PrivateLinkedAccountStore.instance.updateSession(link.id, res.contextState!);
    return _save(session, PrivateAccount(systemKey: system.key, loginMethod: system.loginMethod, baseUrl: baseUrl, displayName: system.displayName, statelessBasePath: system.statelessBasePath!, accessToken: res.accessToken, refreshToken: res.refreshToken, contextState: res.contextState, linkedAccountId: link.id));
  }

  Future<PrivateAccount> _loginToken(_Session session) async {
    final t = _strings();
    final system = session.system!;
    final v = session.values;
    final baseUrl = v['baseUrl'] ?? '';
    final email = v['email'] ?? '';
    final password = v['password'] ?? '';
    final totp = TotpService.secretOf(v['totp'] ?? '');
    final res = await _token.login(basePath: system.statelessBasePath!, baseUrl: baseUrl, email: email, password: password, totpSecret: totp);
    if (!res.success || res.accessToken == null) throw LinkingException(res.message ?? t.privateLinkLoginFailed);
    return _save(session, PrivateAccount(systemKey: system.key, loginMethod: system.loginMethod, baseUrl: baseUrl, displayName: system.displayName, statelessBasePath: system.statelessBasePath!, accessToken: res.accessToken, refreshToken: res.refreshToken, contextState: res.contextState, username: email, password: password, totpSecret: totp));
  }

  /// A scrape system has no login call, so the credentials are proven by fetching the data once: no answer, no user info or
  /// a refusal means they are wrong, and they are not saved.
  Future<PrivateAccount> _loginScrape(_Session session) async {
    final t = _strings();
    final system = session.system!;
    final v = session.values;
    final account = PrivateAccount(systemKey: system.key, loginMethod: system.loginMethod, baseUrl: v['baseUrl'] ?? '', displayName: system.displayName, statelessBasePath: system.statelessBasePath!, username: v['username'] ?? '', password: v['password'] ?? '');
    final ScrapeData data;
    try {
      data = await _scrape.data(account);
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      if (status != null && status >= 400 && status < 500) throw LinkingException(t.privateLinkScrapeRejected);
      rethrow;
    }
    final info = data.userInfo;
    final known = info != null && [info.firstName, info.lastName, info.email].any((s) => s?.trim().isNotEmpty == true);
    if (!known) throw LinkingException(t.privateLinkScrapeRejected);
    return _save(session, account);
  }

  Future<PrivateAccount> _save(_Session session, PrivateAccount account) async {
    final reauth = session.reauthId;
    final withId = reauth == null ? account : PrivateAccount(id: reauth, systemKey: account.systemKey, loginMethod: account.loginMethod, baseUrl: account.baseUrl, displayName: account.displayName, statelessBasePath: account.statelessBasePath, accessToken: account.accessToken, refreshToken: account.refreshToken, contextState: account.contextState, userAgent: account.userAgent, username: account.username, password: account.password, totpSecret: account.totpSecret, linkedAccountId: account.linkedAccountId);
    return PrivateAccountStore.instance.save(withId);
  }

  LinkSession _finish(_Session session, PrivateAccount account) {
    session.step = LinkStep(id: 'done', kind: LinkStepKind.done, doneAccountId: account.id, doneTitle: account.displayName);
    session.status = LinkSessionStatus.done;
    _sessions.remove(session.id);
    return session.view();
  }

  // A linked provider (an identity the school signs in with), linked through the stateless link endpoints.

  Future<void> _startLink(_Session session) async {
    final t = _strings();
    final start = await _links.start(session.providerId);
    session.linkStart = start;
    session.step = LinkStep(id: 'link', kind: LinkStepKind.redirect, title: t.privateLinkSignInTitle, redirect: LinkRedirect(url: start.authorizeUrl, capture: true, callbackPrefix: start.redirectUri, captureCookieDomains: privateCaptureCookieHosts));
  }

  Future<LinkSession> _submitLink(_Session session, Map<String, String> values) async {
    final t = _strings();
    final start = session.linkStart;
    if (start == null) throw LinkingException(t.privateLinkSignInFailed);
    final redirect = privateLinkRedirect(values['callbackUrl'] ?? '', start.redirectUri);
    final code = redirect?.code;
    if (code == null || code.isEmpty) throw LinkingException(redirect?.error ?? t.privateLinkSignInFailed);
    final cookies = [for (final c in jsonDecode(values['cookies'] ?? '[]') as List<dynamic>) {for (final e in (c as Map<String, dynamic>).entries) e.key: '${e.value}'}];
    final link = await _links.complete(session.providerId, start, code, cookies);
    session.step = LinkStep(id: 'done', kind: LinkStepKind.done, doneAccountId: link.id, doneTitle: link.email);
    session.status = LinkSessionStatus.done;
    _sessions.remove(session.id);
    return session.view();
  }

  @override
  Future<LinkSession> poll(String sessionId) async {
    final session = _sessions[sessionId];
    if (session == null) throw LinkingException(_strings().privateLinkSessionGone);
    return session.view();
  }

  @override
  Future<void> cancel(String sessionId) async => _sessions.remove(sessionId);

  /// Removes a school connection, or a linked account when the id is one.
  @override
  Future<void> unlink(String providerId, String accountId) async {
    if (await _stored(accountId) != null) {
      await PrivateAccountStore.instance.remove(accountId);
    } else {
      await PrivateLinkedAccountStore.instance.remove(accountId);
    }
  }
}

class _Session {
  _Session(this.id, this.providerId, {this.system, this.reauthId});

  final String id;
  final String providerId;
  final SchoolSystem? system;
  final String? reauthId;
  final Map<String, String> values = {};
  String? linkedProvider;
  ({String state, String context, String? completePath})? browser;
  PrivateLinkStart? linkStart;
  LinkSessionStatus status = LinkSessionStatus.active;
  late LinkStep step;

  LinkSession view() => LinkSession(sessionId: id, providerId: providerId, flowId: 'main', status: status, step: step);
}
