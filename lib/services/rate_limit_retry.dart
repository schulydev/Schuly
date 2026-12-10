import 'dart:io' show HttpDate;

import 'package:dio/dio.dart';

/// The longest the app waits on a `Retry-After` before it gives up and shows the friendly "too many requests" message.
const Duration maxRetryAfter = Duration(seconds: 10);

/// Used when a 429 names no wait.
const Duration _defaultRetryAfter = Duration(seconds: 1);

const _retriedAfter429 = '_retriedAfter429';

/// A `Retry-After` header as a wait: whole seconds or an HTTP date. Null when it is missing or unreadable.
Duration? parseRetryAfter(String? value, {DateTime? now}) {
  final raw = value?.trim() ?? '';
  if (raw.isEmpty) return null;
  final seconds = int.tryParse(raw);
  if (seconds != null) return seconds < 0 ? null : Duration(seconds: seconds);
  try {
    final wait = HttpDate.parse(raw).difference((now ?? DateTime.now()).toUtc());
    return wait.isNegative ? Duration.zero : wait;
  } on Object {
    return null;
  }
}

/// On HTTP 429 for an idempotent GET, waits what `Retry-After` asks (at most [maxRetryAfter]) and sends the request once more.
/// A longer wait, any other method or a second 429 passes through, so the caller shows the usual message.
class RateLimitRetry extends Interceptor {
  RateLimitRetry(this._dio, {Future<void> Function(Duration)? delay}) : _delay = delay ?? Future<void>.delayed;

  final Dio _dio;
  final Future<void> Function(Duration) _delay;

  @override
  Future<void> onError(DioException err, ErrorInterceptorHandler handler) async {
    final options = err.requestOptions;
    if (err.response?.statusCode != 429 || options.method.toUpperCase() != 'GET' || options.extra[_retriedAfter429] == true) return handler.next(err);
    final wait = parseRetryAfter(err.response?.headers.value('retry-after')) ?? _defaultRetryAfter;
    if (wait > maxRetryAfter) return handler.next(err);
    await _delay(wait);
    options.extra[_retriedAfter429] = true;
    try {
      handler.resolve(await _dio.fetch<dynamic>(options));
    } on DioException catch (retryError) {
      // The nested pass already ran the other error interceptors.
      handler.reject(retryError);
    }
  }
}
