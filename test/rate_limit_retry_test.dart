import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schuly/services/backend_dio.dart';
import 'package:schuly/services/rate_limit_retry.dart';

/// Answers each request with the next scripted status (a 429 may carry a Retry-After).
class _Scripted implements HttpClientAdapter {
  _Scripted(this.answers);

  final List<(int, String?)> answers;
  final List<String> methods = [];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    methods.add(options.method);
    final (status, retryAfter) = answers[methods.length - 1 < answers.length ? methods.length - 1 : answers.length - 1];
    return ResponseBody.fromString('{}', status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
      if (retryAfter != null) 'retry-after': [retryAfter],
    });
  }

  @override
  void close({bool force = false}) {}
}

Dio _client(_Scripted server, List<Duration> waited) {
  final dio = Dio(BaseOptions(baseUrl: 'https://backend.example'))..httpClientAdapter = server;
  dio.interceptors.add(RateLimitRetry(dio, delay: (d) async => waited.add(d)));
  return dio;
}

void main() {
  group('parseRetryAfter', () {
    test('reads seconds and HTTP dates, ignores the rest', () {
      expect(parseRetryAfter('3'), const Duration(seconds: 3));
      expect(parseRetryAfter(' 0 '), Duration.zero);
      expect(parseRetryAfter('-1'), isNull);
      expect(parseRetryAfter(null), isNull);
      expect(parseRetryAfter('soon'), isNull);
      final now = DateTime.utc(2026, 11, 3, 12);
      expect(parseRetryAfter('Tue, 03 Nov 2026 12:00:07 GMT', now: now), const Duration(seconds: 7));
      expect(parseRetryAfter('Tue, 03 Nov 2026 11:59:00 GMT', now: now), Duration.zero);
    });
  });

  group('RateLimitRetry', () {
    test('a GET answered with 429 waits the Retry-After and succeeds on the one retry', () async {
      final server = _Scripted([(429, '2'), (200, null)]);
      final waited = <Duration>[];
      final response = await _client(server, waited).get<dynamic>('/api/grades');
      expect(response.statusCode, 200);
      expect(server.methods, ['GET', 'GET']);
      expect(waited, [const Duration(seconds: 2)]);
    });

    test('a 429 without Retry-After retries after a short default wait', () async {
      final server = _Scripted([(429, null), (200, null)]);
      final waited = <Duration>[];
      await _client(server, waited).get<dynamic>('/api/grades');
      expect(waited, [const Duration(seconds: 1)]);
    });

    test('a second 429 is surfaced, with no third request', () async {
      final server = _Scripted([(429, '1'), (429, '1'), (200, null)]);
      final waited = <Duration>[];
      await expectLater(_client(server, waited).get<dynamic>('/api/grades'), throwsA(isA<DioException>().having((e) => e.response?.statusCode, 'status', 429)));
      expect(server.methods, hasLength(2));
    });

    test('a wait longer than the cap is not waited for', () async {
      final server = _Scripted([(429, '60'), (200, null)]);
      final waited = <Duration>[];
      await expectLater(_client(server, waited).get<dynamic>('/api/grades'), throwsA(isA<DioException>()));
      expect(server.methods, hasLength(1));
      expect(waited, isEmpty);
      expect(maxRetryAfter, const Duration(seconds: 10));
    });

    test('only idempotent GETs are retried', () async {
      final server = _Scripted([(429, '1'), (200, null)]);
      final waited = <Duration>[];
      await expectLater(_client(server, waited).post<dynamic>('/api/absences', data: {}), throwsA(isA<DioException>()));
      expect(server.methods, ['POST']);
    });

    test('other errors pass through untouched', () async {
      final server = _Scripted([(500, null), (200, null)]);
      await expectLater(_client(server, []).get<dynamic>('/api/grades'), throwsA(isA<DioException>()));
      expect(server.methods, hasLength(1));
    });

    test('the backend client has it built in', () async {
      final server = _Scripted([(429, '0'), (200, null)]);
      final dio = backendDio()..httpClientAdapter = server;
      final response = await dio.get<dynamic>('/api/grades');
      expect(response.statusCode, 200);
      expect(server.methods, ['GET', 'GET']);
    });
  });
}
