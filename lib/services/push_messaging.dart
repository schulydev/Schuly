enum PushPermission { notDetermined, denied, granted }

/// A push received while the app is open.
class PushMessage {
  const PushMessage({this.title, this.body, this.data = const {}});

  final String? title;
  final String? body;
  final Map<String, dynamic> data;
}

/// The slice of FCM that [PushService] needs, behind an interface so the service
/// can be unit-tested without the plugin's platform channels.
abstract class PushMessaging {
  Future<PushPermission> permission();
  Future<PushPermission> requestPermission();
  Future<String?> getToken();
  Future<void> deleteToken();
  Stream<String> get onTokenRefresh;
  Stream<Map<String, dynamic>> get onMessageOpenedApp;
  Stream<PushMessage> get onMessage;
  Future<Map<String, dynamic>?> initialMessage();
}
