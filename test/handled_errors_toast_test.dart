import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:schuly/services/api_client.dart';
import 'package:schuly/services/toast_service.dart';

class _NotFound implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async => ResponseBody.fromString('{}', 404, headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      });

  @override
  void close({bool force = false}) {}
}

void main() {
  testWidgets('a failing listing the caller handles shows no toast, an unmarked one does', (tester) async {
    final dio = ApiClient.instance.dio;
    final original = dio.httpClientAdapter;
    dio.httpClientAdapter = _NotFound();
    addTearDown(() => dio.httpClientAdapter = original);

    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: ToastService.navigatorKey,
        localizationsDelegates: FLocalizations.localizationsDelegates,
        supportedLocales: FLocalizations.supportedLocales,
        builder: (context, child) => FTheme(data: FTheme.neutral.light.touch, child: FToaster(child: child!)),
        home: const SizedBox(),
      ),
    );

    await tester.runAsync(() async {
      await dio.get<List<dynamic>>('/api/plugins/demo-token/accounts', options: ApiClient.handled()).then((_) {}, onError: (_) {});
    });
    await tester.pump();
    expect(find.textContaining('404'), findsNothing);

    await tester.runAsync(() async {
      await dio.get<List<dynamic>>('/api/plugins/demo-token/accounts').then((_) {}, onError: (_) {});
    });
    await tester.pump();
    expect(find.textContaining('404'), findsWidgets);
  });
}
