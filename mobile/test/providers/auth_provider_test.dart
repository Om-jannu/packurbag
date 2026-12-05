import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/ai_chat_storage.dart';
import 'package:packurbag/data/api_client.dart';
import 'package:packurbag/models/trip.dart';
import 'package:packurbag/providers/auth_provider.dart';
import 'package:packurbag/providers/repository_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fake_api.dart';
import '../helpers/fake_path_provider.dart';

void main() {
  test("deleting the account removes its AI chats and keeps other accounts'", () async {
    final paths = installFakePathProvider();
    addTearDown(paths.dispose);
    setUpStorage(
      secure: storedTokens(),
      prefs: {
        'session_user': jsonEncode({'_id': 'u1', 'username': 'asha', 'userEmail': 'asha@example.com'}),
        aiChatConversationsKey('u1'): '{}',
        aiChatLastContextKey('u1'): '__general__',
        aiChatConversationsKey('u2'): '{}',
      },
    );
    final container = ProviderContainer(
      overrides: [
        apiClientProvider.overrideWithValue(
          ApiClient.forTesting(adapter: FakeAdapter((o) async => json(200, {'success': true}))),
        ),
      ],
    );
    addTearDown(container.dispose);
    expect((await container.read(authProvider.future))?.id, 'u1');

    await container.read(authProvider.notifier).deleteAccount(password: 'x');

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(aiChatConversationsKey('u1')), isFalse);
    expect(prefs.containsKey(aiChatLastContextKey('u1')), isFalse);
    expect(prefs.getString(aiChatConversationsKey('u2')), '{}');
    expect(container.read(authProvider).value, isNull);
  });

  group('saved trips', () {
    final trip = Trip(
      id: 't1',
      title: 'Goa',
      destination: 'Goa',
      startDate: DateTime.utc(2025, 1, 1),
      endDate: DateTime.utc(2025, 1, 5),
    );

    Future<(ProviderContainer, FakePathProvider)> signedInAsU1() async {
      final paths = installFakePathProvider();
      addTearDown(paths.dispose);
      setUpStorage(
        secure: storedTokens(),
        prefs: {
          'session_user': jsonEncode({'_id': 'u1', 'username': 'asha', 'userEmail': 'asha@example.com'}),
        },
      );
      final container = ProviderContainer(
        overrides: [
          apiClientProvider.overrideWithValue(
            ApiClient.forTesting(adapter: FakeAdapter((o) async => json(200, {'success': true}))),
          ),
        ],
      );
      addTearDown(container.dispose);
      final cache = container.read(tripsCacheRepositoryProvider);
      await cache.write('u1', [trip]);
      await cache.write('u2', [trip]);
      expect((await container.read(authProvider.future))?.id, 'u1');
      return (container, paths);
    }

    File cacheFile(FakePathProvider paths, String userId) =>
        File('${paths.documents.path}/trips_cache/$userId.json');

    test("deleting the account removes its saved trips and keeps other accounts'", () async {
      final (container, paths) = await signedInAsU1();
      expect(cacheFile(paths, 'u1').existsSync(), isTrue);

      await container.read(authProvider.notifier).deleteAccount(password: 'x');

      expect(cacheFile(paths, 'u1').existsSync(), isFalse);
      expect(cacheFile(paths, 'u2').existsSync(), isTrue);
    });

    test('signing out keeps the saved trips for the next sign-in', () async {
      final (container, paths) = await signedInAsU1();

      await container.read(authProvider.notifier).logout();

      expect(container.read(authProvider).value, isNull);
      expect(cacheFile(paths, 'u1').existsSync(), isTrue);
    });
  });
}
