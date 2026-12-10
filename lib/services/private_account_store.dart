import 'dart:convert';

import 'secure_store.dart';
import '../utils/device_strings.dart';

class PrivateAccount {
  /// Stable identity of this connection; the store assigns one on the first save.
  final String id;

  final String systemKey;

  final String loginMethod;
  final String baseUrl;
  final String displayName;

  final String statelessBasePath;

  final String? accessToken;
  final String? refreshToken;

  final String? contextState;

  final String? userAgent;

  final String? username;
  final String? password;

  final String? totpSecret;

  /// The device-held linked account ([PrivateLinkedAccount.id]) this account signs in with.
  final String? linkedAccountId;

  const PrivateAccount({
    this.id = '',
    required this.systemKey,
    required this.loginMethod,
    required this.baseUrl,
    required this.displayName,
    required this.statelessBasePath,
    this.accessToken,
    this.refreshToken,
    this.contextState,
    this.userAgent,
    this.username,
    this.password,
    this.totpSecret,
    this.linkedAccountId,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'systemKey': systemKey,
        'loginMethod': loginMethod,
        'baseUrl': baseUrl,
        'displayName': displayName,
        'statelessBasePath': statelessBasePath,
        'accessToken': accessToken,
        'refreshToken': refreshToken,
        'contextState': contextState,
        'userAgent': userAgent,
        'username': username,
        'password': password,
        'totpSecret': totpSecret,
        'linkedAccountId': linkedAccountId,
      };

  factory PrivateAccount.fromJson(Map<String, dynamic> json) => PrivateAccount(
        id: json['id'] as String? ?? '',
        systemKey: json['systemKey'] as String? ?? '',
        loginMethod: json['loginMethod'] as String? ?? 'oauth-webview',
        baseUrl: json['baseUrl'] as String? ?? '',
        displayName: json['displayName'] as String? ?? deviceStrings().dataSchoolFallback,
        statelessBasePath: json['statelessBasePath'] as String? ?? '',
        accessToken: json['accessToken'] as String?,
        refreshToken: json['refreshToken'] as String?,
        contextState: json['contextState'] as String?,
        userAgent: json['userAgent'] as String?,
        username: json['username'] as String?,
        password: json['password'] as String?,
        totpSecret: json['totpSecret'] as String?,
        linkedAccountId: json['linkedAccountId'] as String?,
      );
}

/// Persists the private-mode accounts and which one is active in the platform keystore
/// (Android EncryptedSharedPreferences / iOS Keychain).
class PrivateAccountStore {
  PrivateAccountStore._();
  static final PrivateAccountStore instance = PrivateAccountStore._();

  static const _key = 'private.accounts';

  /// The format before several accounts: one bare account. Read once, then replaced by [_key].
  static const _legacyKey = 'private.account';

  /// The active account, or null when none is connected.
  Future<PrivateAccount?> load() async {
    final state = await _read();
    return state.active;
  }

  Future<List<PrivateAccount>> list() async => (await _read()).accounts;

  Future<String?> activeId() async => (await _read()).active?.id;

  /// Adds the account, or replaces the one with the same id. The first account becomes the active one.
  /// An account without an id gets one; the saved account is returned.
  Future<PrivateAccount> save(PrivateAccount account) async {
    final state = await _read();
    final saved = account.id.isEmpty ? _withId(account, _newId(account)) : account;
    final accounts = [...state.accounts];
    final at = accounts.indexWhere((a) => a.id == saved.id);
    if (at >= 0) {
      accounts[at] = saved;
    } else {
      accounts.add(saved);
    }
    await _write(accounts, state.activeId ?? saved.id);
    return saved;
  }

  Future<void> setActive(String id) async {
    final state = await _read();
    if (state.accounts.any((a) => a.id == id)) await _write(state.accounts, id);
  }

  /// Removes the account; when it was the active one the first remaining account takes over.
  Future<void> remove(String id) async {
    final state = await _read();
    final accounts = [for (final a in state.accounts) if (a.id != id) a];
    if (accounts.isEmpty) return clear();
    await _write(accounts, state.active?.id == id ? accounts.first.id : state.activeId);
  }

  Future<void> clear() async {
    await SecureStore.delete(_key);
    await SecureStore.delete(_legacyKey);
  }

  Future<({List<PrivateAccount> accounts, String? activeId, PrivateAccount? active})> _read() async {
    final raw = await SecureStore.read(_key);
    if (raw != null) {
      try {
        final json = jsonDecode(raw) as Map<String, dynamic>;
        final accounts = [for (final a in json['accounts'] as List<dynamic>? ?? const []) PrivateAccount.fromJson(a as Map<String, dynamic>)];
        return _state(accounts, json['active'] as String?);
      } catch (_) {
        return _state(const [], null);
      }
    }
    final legacy = await SecureStore.read(_legacyKey);
    if (legacy == null) return _state(const [], null);
    try {
      final account = PrivateAccount.fromJson(jsonDecode(legacy) as Map<String, dynamic>);
      final migrated = account.id.isEmpty ? _withId(account, _newId(account)) : account;
      await _write([migrated], migrated.id);
      await SecureStore.delete(_legacyKey);
      return _state([migrated], migrated.id);
    } catch (_) {
      return _state(const [], null);
    }
  }

  ({List<PrivateAccount> accounts, String? activeId, PrivateAccount? active}) _state(List<PrivateAccount> accounts, String? activeId) {
    PrivateAccount? active;
    for (final a in accounts) {
      if (a.id == activeId) active = a;
    }
    active ??= accounts.isEmpty ? null : accounts.first;
    return (accounts: accounts, activeId: active?.id, active: active);
  }

  Future<void> _write(List<PrivateAccount> accounts, String? activeId) => SecureStore.write(_key, jsonEncode({'active': activeId, 'accounts': [for (final a in accounts) a.toJson()]}));

  static int _counter = 0;

  static String _newId(PrivateAccount a) => '${a.systemKey}-${DateTime.now().microsecondsSinceEpoch}-${_counter++}';

  static PrivateAccount _withId(PrivateAccount a, String id) => PrivateAccount(
        id: id,
        systemKey: a.systemKey,
        loginMethod: a.loginMethod,
        baseUrl: a.baseUrl,
        displayName: a.displayName,
        statelessBasePath: a.statelessBasePath,
        accessToken: a.accessToken,
        refreshToken: a.refreshToken,
        contextState: a.contextState,
        userAgent: a.userAgent,
        username: a.username,
        password: a.password,
        totpSecret: a.totpSecret,
        linkedAccountId: a.linkedAccountId,
      );
}
