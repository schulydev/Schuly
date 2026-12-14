import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:schuly_api/schuly_api.dart';

import '../config/firebase_config.dart';
import '../ui/dashboard/tab_requests.dart';
import 'backbone/school_backbone.dart';
import 'notification_api.dart';
import 'push_messaging.dart';
import 'toast_service.dart';
import '../utils/device_strings.dart';

enum PushStatus { unavailable, off, denied, on }

/// Owns push enablement, the registered device token and notification
/// preferences. Talks to FCM only through [PushMessaging], so it (and its
/// tests) never touch platform channels - `lib/services/firebase_push.dart`
/// is the only place that wires a real [PushMessaging] in.
class PushService extends ChangeNotifier {
  PushService._() : _api = const NotificationApi(), _supported = FirebaseConfig.isConfigured, _showForeground = ToastService.notice;

  static final PushService instance = PushService._();

  @visibleForTesting
  PushService.forTest({required PushMessaging messaging, required NotificationApi api, bool supported = true, void Function(String title, String? body, VoidCallback onTap)? showForeground})
    : _api = api,
      _supported = supported,
      _showForeground = showForeground ?? ToastService.notice;

  final NotificationApi _api;
  final bool _supported;
  final void Function(String title, String? body, VoidCallback onTap) _showForeground;

  static const _promptedKey = 'push.prompted.v1';

  PushMessaging? _messaging;
  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<Map<String, dynamic>>? _messageOpenedSub;
  StreamSubscription<PushMessage>? _messageSub;

  PushStatus _status = PushStatus.unavailable;
  NotificationPreferencesDto _preferences = NotificationApi.defaults;
  bool _busy = false;
  String? _registeredToken;

  bool get supported => _supported;
  PushStatus get status => _status;
  NotificationPreferencesDto get preferences => _preferences;
  bool get busy => _busy;

  String get _platform => defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';
  String get _locale => PlatformDispatcher.instance.locale.languageCode == 'de' ? 'de' : 'en';

  Future<void> attach(PushMessaging messaging) async {
    if (identical(_messaging, messaging)) return;
    await _tokenRefreshSub?.cancel();
    await _messageOpenedSub?.cancel();
    await _messageSub?.cancel();
    _messaging = messaging;
    _tokenRefreshSub = messaging.onTokenRefresh.listen(_onTokenRefresh);
    _messageOpenedSub = messaging.onMessageOpenedApp.listen(_handleTap);
    _messageSub = messaging.onMessage.listen(_onForegroundMessage);
    final initial = await messaging.initialMessage();
    if (initial != null) _handleTap(initial);
    if (_supported && _status == PushStatus.unavailable) {
      _status = PushStatus.off;
      notifyListeners();
    }
  }

  Future<void> onSignedIn() async {
    final messaging = _messaging;
    if (messaging == null || !_supported || !Backbone.current.can(BackboneCapability.push) || _busy) return;
    _busy = true;
    notifyListeners();
    try {
      switch (await messaging.permission()) {
        case PushPermission.granted:
          await _registerAndLoad(messaging);
        case PushPermission.denied:
          _status = PushStatus.denied;
        case PushPermission.notDetermined:
          _status = PushStatus.off;
      }
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  /// True when the one-time "turn on notifications" sheet should be shown: push
  /// works in this build, we are in account mode, the OS has not been asked yet
  /// and we have not offered it before.
  Future<bool> shouldPrompt() async {
    final messaging = _messaging;
    if (messaging == null || !_supported || !Backbone.current.can(BackboneCapability.push)) return false;
    if ((await SharedPreferences.getInstance()).getBool(_promptedKey) ?? false) return false;
    return await messaging.permission() == PushPermission.notDetermined;
  }

  bool _promptClaimed = false;

  /// Claims the one-time prompt: true for exactly one caller, however many ask at once. The flag is set before any await,
  /// so a concurrent caller cannot pass the same checks; the claim is persisted so it holds across launches.
  Future<bool> claimPrompt() async {
    if (_promptClaimed) return false;
    _promptClaimed = true;
    if (!await shouldPrompt()) {
      _promptClaimed = false;
      return false;
    }
    await markPrompted();
    return true;
  }

  Future<void> markPrompted() async => (await SharedPreferences.getInstance()).setBool(_promptedKey, true);

  Future<bool> enable() async {
    final messaging = _messaging;
    if (messaging == null || !_supported || _busy) return false;
    _busy = true;
    notifyListeners();
    try {
      switch (await messaging.requestPermission()) {
        case PushPermission.granted:
          await _registerAndLoad(messaging);
          return _status == PushStatus.on;
        case PushPermission.denied:
          _status = PushStatus.denied;
          return false;
        case PushPermission.notDetermined:
          _status = PushStatus.off;
          return false;
      }
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<void> disable() async {
    if (_busy) return;
    _busy = true;
    notifyListeners();
    try {
      final token = _registeredToken;
      if (token != null) {
        try {
          await _api.deleteDevice(token);
        } catch (_) {
          // The backend didn't hear about it, but the device is dropping the
          // token below regardless - it just won't receive pushes any more.
        }
        try {
          await _messaging?.deleteToken();
        } catch (_) {
          // Local cleanup is best-effort too; nothing the user can act on.
        }
        _registeredToken = null;
      }
      _status = PushStatus.off;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<void> setPreferences(NotificationPreferencesDto preferences) async {
    final previous = _preferences;
    _preferences = preferences;
    notifyListeners();
    try {
      await _api.putPreferences(preferences);
    } catch (e) {
      _preferences = previous;
      notifyListeners();
      ToastService.error(deviceStrings().toastPushSaveFailed, e);
    }
  }

  Future<void> onSignOut() async {
    final token = _registeredToken;
    if (token != null) {
      try {
        await _api.deleteDevice(token);
      } catch (_) {
        // The session is going away either way; the backend row is stale but harmless.
      }
    }
    _registeredToken = null;
    _preferences = NotificationApi.defaults;
    _status = _messaging != null ? PushStatus.off : PushStatus.unavailable;
    notifyListeners();
  }

  Future<void> _registerAndLoad(PushMessaging messaging) async {
    String? token;
    try {
      token = await messaging.getToken();
    } catch (_) {
      // No token from the platform (e.g. APNs unreachable): push stays off instead of an unhandled error.
    }
    if (token == null || !await _registerToken(token)) {
      _status = PushStatus.off;
      return;
    }
    await _loadPreferences();
    _status = PushStatus.on;
  }

  Future<bool> _registerToken(String token) async {
    try {
      await _api.registerDevice(token: token, platform: _platform, locale: _locale);
      _registeredToken = token;
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _loadPreferences() async {
    try {
      _preferences = await _api.getPreferences();
    } catch (_) {
      // Keep whatever preferences are already held; a failed read shouldn't block sign-in.
    }
  }

  void _onTokenRefresh(String token) {
    if (_status != PushStatus.on) return;
    unawaited(_registerToken(token));
  }

  void _onForegroundMessage(PushMessage message) {
    final title = message.title;
    final body = message.body;
    if ((title == null || title.isEmpty) && (body == null || body.isEmpty)) return;
    final hasTitle = title != null && title.isNotEmpty;
    _showForeground(hasTitle ? title : body!, hasTitle ? body : null, () => _handleTap(message.data));
  }

  void _handleTap(Map<String, dynamic> data) {
    final tab = TabRequests.tabForType(data['type']?.toString());
    if (tab != null) TabRequests.request(tab);
  }

  @override
  void dispose() {
    _tokenRefreshSub?.cancel();
    _messageOpenedSub?.cancel();
    _messageSub?.cancel();
    super.dispose();
  }
}
