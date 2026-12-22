import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:schuly_api/schuly_api.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/school_system.dart';
import '../domain/my_school.dart';
import 'api_client.dart';
import 'backbone/school_backbone.dart';
import 'private_account_store.dart';
import 'school_systems_service.dart';

class ActiveAccountService extends ChangeNotifier {
  ActiveAccountService._();
  static final ActiveAccountService instance = ActiveAccountService._();

  /// A standalone instance for widget tests, so they don't share (or race)
  /// the app-wide singleton's state.
  @visibleForTesting
  ActiveAccountService.forTest();

  static const _activeIdKey = 'accounts.active_id';

  List<MySchool> _schools = const [];
  String? _activeId;
  bool _loading = false;
  bool _refreshed = false;
  Object? _error;

  List<MySchool> get schools => _schools;
  bool get loading => _loading;
  Object? get error => _error;

  /// Test-only: seeds schools/active id directly, bypassing the network
  /// `refresh()` call and its `SharedPreferences` persistence.
  @visibleForTesting
  void setSchoolsForTest(List<MySchool> schools, {String? activeId}) {
    _schools = schools;
    _activeId = activeId;
    _refreshed = true;
    notifyListeners();
  }

  MySchool? get active {
    if (_schools.isEmpty) return null;
    if (_activeId != null) {
      for (final s in _schools) {
        if (s.id == _activeId) return s;
      }
    }
    return _schools.first;
  }

  /// Private mode: the school connections kept on this device, the active one being the store's.
  Future<void> _refreshPrivate() async {
    final store = PrivateAccountStore.instance;
    final accounts = await store.list();
    _schools = [
      for (final a in accounts)
        MySchool(id: a.id, name: a.displayName, email: a.username, provider: a.systemKey, pluginAccountId: a.id, schoolSystemKey: a.systemKey),
    ];
    _activeId = await store.activeId();
  }

  Future<void> refresh() async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      if (!Backbone.current.can(BackboneCapability.crossDeviceSync)) {
        await _refreshPrivate();
        return;
      }
      final api = ApiClient.instance.api;
      final res = await api.getSchoolsApi().apiSchoolsMySchoolsGet();
      final data = res.data;

      final pluginBySchoolId = await _detectPluginAccounts();
      _schools = data == null
          ? const []
          : data.map((dto) {
              final info = pluginBySchoolId[dto.id];
              return MySchool.fromDto(dto,
                  provider: info?.provider ?? '',
                  pluginBasePath: info?.pluginBasePath,
                  pluginAccountId: info?.accountId);
            }).toList(growable: false);

      final prefs = await SharedPreferences.getInstance();
      final persisted = prefs.getString(_activeIdKey);
      if (persisted != null && _schools.any((s) => s.id == persisted)) {
        _activeId = persisted;
      } else {
        _activeId = _schools.isEmpty ? null : _schools.first.id;
        if (_activeId != null) {
          await prefs.setString(_activeIdKey, _activeId!);
        } else {
          await prefs.remove(_activeIdKey);
        }
      }
    } catch (e) {
      _error = e;
    } finally {
      _loading = false;
      _refreshed = true;
      notifyListeners();
    }
  }

  /// Completes once the schools, and the plugin account of each, have been asked for at least once and nothing is loading, or after
  /// [timeout]. For what opens before the dashboard has loaded them (a widget tap on a cold start): without the active school's plugin
  /// account there is no way to tell a school that offers the card from one that does not.
  Future<void> settled({Duration timeout = const Duration(seconds: 12)}) async {
    if (_refreshed && !_loading) return;
    final done = Completer<void>();
    void check() {
      if (_refreshed && !_loading && !done.isCompleted) done.complete();
    }

    addListener(check);
    try {
      await done.future.timeout(timeout);
    } on TimeoutException {
      // Whatever is known by now is what there is.
    } finally {
      removeListener(check);
    }
  }

  Future<Map<String, ({String provider, String accountId, String? pluginBasePath})>>
      _detectPluginAccounts() async {
    try {
      final api = ApiClient.instance.api;
      final dio = ApiClient.instance.dio;
      final me = await api.getAuthApi().apiAuthMeGet();
      final appUserId = me.data?.id;
      if (appUserId == null) return const {};

      final usersRes =
          await api.getSchoolUsersApi().apiSchoolUsersGet();
      final schoolIdByUser = <String, String>{
        for (final u in (usersRes.data ?? const <SchoolUserDto>[]))
          if (u.id != null && u.schoolId != null) u.id!: u.schoolId!,
      };

      List<SchoolSystem> systems;
      try {
        systems = await SchoolSystemsService.fetch();
      } catch (e, st) {
        debugPrint('ActiveAccountService: failed to fetch school systems: $e\n$st');
        systems = const [];
      }

      final out =
          <String, ({String provider, String accountId, String? pluginBasePath})>{};
      for (final sys in systems) {
        final base = sys.pluginBasePath;
        if (base == null || base.isEmpty) continue;
        try {
          final res = await dio.get<List<dynamic>>('$base/accounts', options: ApiClient.handled());
          for (final a in (res.data ?? const []).cast<Map<String, dynamic>>()) {
            final suId = a['schoolUserId'] as String?;
            final accId = a['id'] as String?;
            final schoolId = suId == null ? null : schoolIdByUser[suId];
            if (schoolId != null && accId != null) {
              out[schoolId] =
                  (provider: sys.key, accountId: accId, pluginBasePath: base);
            }
          }
        } catch (e, st) {
          debugPrint('ActiveAccountService: failed to list ${sys.key} accounts: $e\n$st');
        }
      }
      return out;
    } catch (e, st) {
      debugPrint('ActiveAccountService: plugin detection failed: $e\n$st');
      return const {};
    }
  }

  Future<void> setActive(String id) async {
    if (_activeId == id) return;
    _activeId = id;
    if (!Backbone.current.can(BackboneCapability.crossDeviceSync)) {
      await PrivateAccountStore.instance.setActive(id);
    } else {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_activeIdKey, id);
    }
    notifyListeners();
  }

  /// Resolves a school's plugin account, re-running detection when the id is
  /// missing - startup detection is best-effort and can fail transiently.
  Future<({String accountId, String basePath})?> resolvePluginTarget(MySchool school) async {
    final id = school.pluginAccountId;
    final base = school.pluginBasePath;
    if (id != null && base != null && base.isNotEmpty) return (accountId: id, basePath: base);
    final detected = (await _detectPluginAccounts())[school.id];
    final detectedBase = detected?.pluginBasePath;
    if (detected == null || detectedBase == null || detectedBase.isEmpty) return null;
    return (accountId: detected.accountId, basePath: detectedBase);
  }

  Future<void> removeSchool(MySchool school) async {
    final target = await resolvePluginTarget(school);
    if (target == null) {
      throw Exception('Could not resolve the connected account for ${school.name}. Check your connection and try again.');
    }
    await ApiClient.instance.dio.delete<dynamic>('${target.basePath}/accounts/${target.accountId}');
    if (_activeId == school.id) {
      _activeId = null;
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_activeIdKey);
    }
    await refresh();
  }

  Future<void> clear() async {
    _schools = const [];
    _activeId = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_activeIdKey);
    notifyListeners();
  }

  static Future<String?> persistedActiveId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_activeIdKey);
  }
}
