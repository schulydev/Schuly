import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../domain/private_data.dart';
import 'backend_dio.dart';
import 'browser_sign_in_result.dart';
import 'private_account_store.dart';
import 'private_linked_account_store.dart';
import 'totp_service.dart';

/// Client for the backend's stateless **token-strategy** proxy used in private
/// mode. A headless login mints a bearer token (+ refreshable session); data is
/// then fetched with that token. All endpoints are anonymous: the caller
/// supplies its own credentials (token + context_state) per request; nothing is
/// stored server-side. The system's stateless route comes from the catalog.
class TokenProxyClient {
  TokenProxyClient._()
      : _dio = backendDio(
          connectTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 60),
        );
  static final TokenProxyClient instance = TokenProxyClient._();

  @visibleForTesting
  TokenProxyClient.withDio(this._dio);

  final Dio _dio;

  /// Headless credential login (private mode): POST email + password (+ TOTP) to
  /// the stateless `/login` and get back tokens + the rotated context_state.
  Future<PrivateRefreshResult> login({
    required String basePath,
    required String baseUrl,
    required String email,
    required String password,
    String? totpSecret,
  }) async {
    final res = await _dio.post<Map<String, dynamic>>(
      '$basePath/login',
      data: {
        'baseUrl': baseUrl,
        'email': email,
        'password': password,
        'totpSecret': totpSecret,
      },
    );
    return _parse(res.data ?? const {});
  }

  /// Finishes a browser sign-in (private mode) at the catalog-given [completePath].
  Future<PrivateRefreshResult> completeBrowser({required String completePath, required String baseUrl, required BrowserSignInResult sign}) async {
    final res = await _dio.post<Map<String, dynamic>>(completePath, data: {'baseUrl': baseUrl, ...sign.fields});
    return _parse(res.data ?? const {});
  }

  Future<PrivateRefreshResult> refresh({
    required String basePath,
    required String baseUrl,
    required String userAgent,
    required String contextState,
  }) async {
    final res = await _dio.post<Map<String, dynamic>>(
      '$basePath/refresh',
      data: {
        'baseUrl': baseUrl,
        'userAgent': userAgent,
        // Send the opaque blob as a JSON object, not a string.
        'contextState': jsonDecode(contextState),
      },
    );
    return _parse(res.data ?? const {});
  }

  /// Builds the result from a stateless login/refresh response. The opaque
  /// rotated context_state is re-encoded to a JSON string for storage.
  PrivateRefreshResult _parse(Map<String, dynamic> m) {
    final rotated = m['contextState'];
    return PrivateRefreshResult(
      success: m['success'] as bool? ?? false,
      message: m['message'] as String?,
      accessToken: m['accessToken'] as String?,
      refreshToken: m['refreshToken'] as String?,
      webSessionId: m['webSessionId'] as String?,
      webSessionUserId: m['webSessionUserId'] as String?,
      webSessionTransId: m['webSessionTransId'] as String?,
      contextState: rotated == null ? null : jsonEncode(rotated),
    );
  }

  Future<List<PrivateGrade>> grades(PrivateAccount a) =>
      _list('/grades', a, PrivateGrade.fromJson);

  Future<List<PrivateExam>> exams(PrivateAccount a) =>
      _list('/exams', a, PrivateExam.fromJson);

  Future<List<PrivateAbsence>> absences(PrivateAccount a) =>
      _list('/absences', a, PrivateAbsence.fromJson);

  Future<List<PrivateAgendaEvent>> agenda(PrivateAccount a) =>
      _list('/agenda', a, PrivateAgendaEvent.fromJson);

  Future<List<PrivateSemesterReport>> semesterReports(PrivateAccount a) =>
      _list('/semester-reports', a, PrivateSemesterReport.fromJson);

  Future<List<PrivateDocument>> documents(PrivateAccount a) =>
      _list('/documents', a, PrivateDocument.fromJson);

  /// The bytes of one document, through [send] so an expired sign-in refreshes once like any stateless call.
  Future<List<int>> downloadDocument(PrivateAccount a, String id) async {
    final res = await send<List<int>>(a, 'GET', '${a.statelessBasePath}/documents/download', query: {'id': id}, responseType: ResponseType.bytes);
    final bytes = res.data;
    if (bytes == null) throw Exception('The server returned an empty document.');
    return bytes;
  }

  Future<PrivateUserInfo?> userInfo(PrivateAccount a) async {
    final res = await _dio.get<Map<String, dynamic>>(
      '${a.statelessBasePath}/userinfo',
      options: Options(headers: _headers(a)),
    );
    return res.data == null ? null : PrivateUserInfo.fromJson(res.data!);
  }

  Future<TokenPrivateData> fetchAll(PrivateAccount account) async {
    try {
      return await _fetchAll(account);
    } on DioException catch (e) {
      if (e.response?.statusCode != 401) rethrow;
      final refreshed = await _refreshAccount(account);
      if (refreshed == null) rethrow;
      // Persist the rotated context_state before fetching, so a failing fetch cannot drop it.
      await PrivateAccountStore.instance.save(refreshed);
      return await _fetchAll(refreshed);
    }
  }

  /// Fetches every section at once. One section the school fails to answer does not cost the
  /// others; only a refused token (the caller refreshes it) or a total failure throws. Reports and
  /// documents are optional: a system without those routes (404) leaves them null without counting as a failure.
  Future<TokenPrivateData> _fetchAll(PrivateAccount a) async {
    final failed = <String>{};
    DioException? failure;
    Future<T> section<T>(String name, Future<T> fetch, T fallback) async {
      try {
        return await fetch;
      } on DioException catch (e) {
        if (e.response?.statusCode == 401) rethrow;
        failed.add(name);
        failure ??= e;
        return fallback;
      }
    }

    Future<List<T>?> optional<T>(String name, Future<List<T>> fetch) async {
      try {
        return await fetch;
      } on DioException catch (e) {
        final status = e.response?.statusCode;
        if (status == 401) rethrow;
        if (status == 404 || status == 405 || status == 501) return null;
        failed.add(name);
        return null;
      }
    }

    final info = section<PrivateUserInfo?>('userInfo', userInfo(a), null);
    final g = section('grades', grades(a), const <PrivateGrade>[]);
    final e = section('exams', exams(a), const <PrivateExam>[]);
    final ab = section('absences', absences(a), const <PrivateAbsence>[]);
    final ag = section('agenda', agenda(a), const <PrivateAgendaEvent>[]);
    final rep = optional('reports', semesterReports(a));
    final doc = optional('documents', documents(a));
    await Future.wait<Object?>([info, g, e, ab, ag, rep, doc]);
    if (failed.where(_core.contains).length == _core.length) throw failure!;
    return TokenPrivateData(
      userInfo: await info,
      grades: await g,
      exams: await e,
      absences: await ab,
      agenda: await ag,
      reports: await rep,
      documents: await doc,
      failed: failed,
    );
  }

  static const _core = {'userInfo', 'grades', 'exams', 'absences', 'agenda'};

  /// Re-establishes a token, returning an account carrying the new token and
  /// rotated context_state, or null if it isn't possible / failed. Tries the
  /// cheap passwordless refresh first; if that's unavailable or rejected, falls
  /// back to a full credential re-login from the vaulted email/password/seed -
  /// Schuly regenerates the OTP itself, so the user is never prompted.
  Future<PrivateAccount?> _refreshAccount(PrivateAccount a) async {
    final link = a.linkedAccountId == null ? null : await PrivateLinkedAccountStore.instance.get(a.linkedAccountId!);
    for (final session in {a.contextState, link?.sessionCookies}.whereType<String>()) {
      try {
        final r = await refresh(
          basePath: a.statelessBasePath,
          baseUrl: a.baseUrl,
          userAgent: a.userAgent ?? '',
          contextState: session,
        );
        if (r.success && r.accessToken != null) {
          if (link != null && r.contextState != null) await PrivateLinkedAccountStore.instance.updateSession(link.id, r.contextState!);
          return _applied(a, r);
        }
      } on DioException {
        // An HTTP failure falls through to the next session, then the credential relogin below.
      }
    }
    return _credentialRelogin(a);
  }

  Future<PrivateAccount?> _credentialRelogin(PrivateAccount a) async {
    final email = a.username;
    final password = a.password;
    if (email == null || email.isEmpty || password == null || password.isEmpty) {
      return null;
    }
    try {
      final r = await login(
        basePath: a.statelessBasePath,
        baseUrl: a.baseUrl,
        email: email,
        password: password,
        totpSecret: TotpService.secretOf(a.totpSecret),
      );
      if (!r.success || r.accessToken == null) return null;
      return _applied(a, r);
    } on DioException {
      // Let the caller rethrow the original 401 instead of this one.
      return null;
    }
  }

  PrivateAccount _applied(PrivateAccount a, PrivateRefreshResult r) =>
      PrivateAccount(
        id: a.id,
        systemKey: a.systemKey,
        loginMethod: a.loginMethod,
        baseUrl: a.baseUrl,
        displayName: a.displayName,
        statelessBasePath: a.statelessBasePath,
        accessToken: r.accessToken,
        refreshToken: r.refreshToken ?? a.refreshToken,
        contextState: r.contextState ?? a.contextState,
        userAgent: a.userAgent,
        username: a.username,
        password: a.password,
        totpSecret: a.totpSecret,
        linkedAccountId: a.linkedAccountId,
      );

  Future<List<T>> _list<T>(
    String path,
    PrivateAccount a,
    T Function(Map<String, dynamic>) fromJson,
  ) async {
    final res = await _dio.get<List<dynamic>>('${a.statelessBasePath}$path',
        options: Options(headers: _headers(a)));
    return (res.data ?? const [])
        .map((e) => fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// Calls any stateless endpoint with the account's headers. When the token is refused (401) or the
  /// school sign-in has expired (409 `signin_expired`, or the older code that stateless endpoints may still send) it refreshes once, persists the
  /// rotated session and retries.
  Future<Response<T>> send<T>(PrivateAccount a, String method, String path, {Object? data, Map<String, dynamic>? query, ResponseType? responseType}) async {
    Future<Response<T>> call(PrivateAccount acc) => _dio.request<T>(path, data: data, queryParameters: query, options: Options(method: method, headers: _headers(acc), responseType: responseType));
    try {
      return await call(a);
    } on DioException catch (e) {
      final body = e.response?.data;
      final expired = e.response?.statusCode == 401 || (e.response?.statusCode == 409 && body is Map && (body['code'] == 'signin_expired' || body['code'] == 'schulnetz_signin_expired'));
      if (!expired) rethrow;
      final refreshed = await _refreshAccount(a);
      if (refreshed == null) rethrow;
      await PrivateAccountStore.instance.save(refreshed);
      return await call(refreshed);
    }
  }

  Map<String, String> _headers(PrivateAccount a) => {
        'X-Plugin-Token': a.accessToken ?? '',
        'X-Provider-Base-Url': a.baseUrl,
      };
}

class TokenPrivateData {
  final PrivateUserInfo? userInfo;
  final List<PrivateGrade> grades;
  final List<PrivateExam> exams;
  final List<PrivateAbsence> absences;
  final List<PrivateAgendaEvent> agenda;

  /// Null when the system has no such route or answering failed; then the section is unavailable here.
  final List<PrivateSemesterReport>? reports;
  final List<PrivateDocument>? documents;

  /// The sections ('userInfo', 'grades', 'exams', 'absences', 'agenda', 'reports', 'documents') that could not be fetched.
  final Set<String> failed;

  const TokenPrivateData({
    required this.userInfo,
    required this.grades,
    required this.exams,
    required this.absences,
    required this.agenda,
    this.reports,
    this.documents,
    this.failed = const {},
  });

  /// How many sections could not be fetched.
  int get failedSections => failed.length;
}
