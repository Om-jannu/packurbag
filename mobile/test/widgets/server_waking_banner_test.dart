import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:packurbag/data/api_client.dart';
import 'package:packurbag/providers/repository_providers.dart';
import 'package:packurbag/widgets/server_waking_banner.dart';

import '../helpers/fake_api.dart';

void main() {
  setUp(() => setUpStorage(secure: storedTokens()));

  testWidgets('shows the waking-up text only while a request is slow', (tester) async {
    final pending = Completer<ResponseBody>();
    final client = ApiClient.forTesting(
      adapter: FakeAdapter((o) => pending.future),
      slowAfter: const Duration(milliseconds: 50),
    );

    await tester.pumpWidget(ProviderScope(
      overrides: [apiClientProvider.overrideWithValue(client)],
      child: const MaterialApp(home: Scaffold(body: ServerWakingBanner())),
    ));
    expect(find.text(serverWakingMessage), findsNothing);

    late Future<Map<String, dynamic>> request;
    await tester.runAsync(() async {
      request = client.get('/trips');
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump();
    expect(find.text(serverWakingMessage), findsOneWidget);

    await tester.runAsync(() async {
      pending.complete(json(200, {'success': true}));
      await request;
    });
    await tester.pump();
    expect(find.text(serverWakingMessage), findsNothing);
  });
}
