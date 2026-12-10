/// A finished browser sign-in: the callback URL the school redirected to, and the context to send with it.
class BrowserSignInResult {
  final String callbackUrl;
  final String context;
  final String? completePath;
  const BrowserSignInResult({required this.callbackUrl, required this.context, this.completePath});

  Map<String, String> get fields => {'browserCallbackUrl': callbackUrl, 'browserContext': context};
}
