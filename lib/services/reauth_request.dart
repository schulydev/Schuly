import 'package:dio/dio.dart';

/// The linked account whose school login is no longer valid, with what the link flow needs to sign it in again.
class ReauthRequest {
  const ReauthRequest({required this.providerId, required this.accountId, required this.title});

  final String providerId;
  final String accountId;
  final String title;

  @override
  bool operator ==(Object other) => other is ReauthRequest && other.providerId == providerId && other.accountId == accountId;

  @override
  int get hashCode => Object.hash(providerId, accountId);
}

/// True when [error] says the school sign-in is no longer valid: the school (or the proxy) refused the login (401), or the
/// proxy reported `signin_expired`. Network and server errors are not.
bool isSignInFailure(Object? error) {
  if (error is! DioException) return false;
  final status = error.response?.statusCode;
  if (status == 401) return true;
  final body = error.response?.data;
  return status == 409 && body is Map && (body['code'] == 'signin_expired' || body['code'] == 'schulnetz_signin_expired');
}
