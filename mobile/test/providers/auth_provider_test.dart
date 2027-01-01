import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/ai_chat_storage.dart';
import 'package:packurbag/data/api_client.dart';
import 'package:packurbag/data/budget_alerts.dart';
import 'package:packurbag/data/leave_checklist.dart';
import 'package:packurbag/data/repositories/lost_phone_card_repository.dart';
import 'package:packurbag/data/trip_zone.dart';
import 'package:packurbag/data/split_repository.dart';
import 'package:packurbag/data/entry_checklist.dart';
import 'package:packurbag/data/repositories/check_in_repository.dart';
import 'package:packurbag/data/repositories/emergency_card_repository.dart';
import 'package:packurbag/models/trip.dart';
import 'package:packurbag/providers/auth_provider.dart';
import 'package:packurbag/providers/repository_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fake_api.dart';
import '../helpers/fake_notifications.dart';
import '../helpers/fake_path_provider.dart';
import 'package:packurbag/services/split_request_notifier.dart';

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

  test("deleting the account removes its emergency card and entry checklists, not other accounts'", () async {
    final paths = installFakePathProvider();
    addTearDown(paths.dispose);
    setUpStorage(
      secure: storedTokens(),
      prefs: {
        'session_user': jsonEncode({'_id': 'u1', 'username': 'asha', 'userEmail': 'asha@example.com'}),
        emergencyCardKey('u1'): 'enc1:AAAA',
        emergencyCardKey('u2'): 'enc1:BBBB',
        entryChecklistKey('u1', 't1'): '[]',
        entryChecklistKey('u1', 't2'): '[]',
        entryChecklistKey('u2', 't1'): '[]',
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
    expect(prefs.containsKey(emergencyCardKey('u1')), isFalse);
    expect(prefs.containsKey(entryChecklistKey('u1', 't1')), isFalse);
    expect(prefs.containsKey(entryChecklistKey('u1', 't2')), isFalse);
    expect(prefs.getString(emergencyCardKey('u2')), 'enc1:BBBB');
    expect(prefs.containsKey(entryChecklistKey('u2', 't1')), isTrue);
  });

  test("deleting the account removes its expense splits and budget alert state, not other accounts'", () async {
    final paths = installFakePathProvider();
    addTearDown(paths.dispose);
    setUpStorage(
      secure: storedTokens(),
      prefs: {
        'session_user': jsonEncode({'_id': 'u1', 'username': 'asha', 'userEmail': 'asha@example.com'}),
        tripSplitKey('u1', 't1'): '{"people":[{"id":"a","name":"Ravi"}],"splits":{}}',
        tripSplitKey('u1', 't2'): '{}',
        tripSplitKey('u2', 't1'): '{"people":[{"id":"a","name":"Mina"}],"splits":{}}',
        budgetAlertsKey('u1', 't1'): '{}',
        budgetAlertsKey('u2', 't1'): '{}',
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
    expect(prefs.containsKey(tripSplitKey('u1', 't1')), isFalse);
    expect(prefs.containsKey(tripSplitKey('u1', 't2')), isFalse);
    expect(prefs.containsKey(budgetAlertsKey('u1', 't1')), isFalse);
    expect(prefs.containsKey(tripSplitKey('u2', 't1')), isTrue);
    expect(prefs.containsKey(budgetAlertsKey('u2', 't1')), isTrue);
  });

  test("deleting the account removes its leave checklists, trip zones and lost-phone card, not other accounts'", () async {
    final paths = installFakePathProvider();
    addTearDown(paths.dispose);
    const channel = MethodChannel('com.packurbag.app/widget');
    final widgetCalls = <String>[];
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      widgetCalls.add(call.method);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    setUpStorage(
      secure: storedTokens(),
      prefs: {
        'session_user': jsonEncode({'_id': 'u1', 'username': 'asha', 'userEmail': 'asha@example.com'}),
        leaveChecklistKey('u1', 't1'): '{"template":"general","entries":[]}',
        leaveChecklistKey('u1', 't2'): '{"template":"general","entries":[]}',
        leaveChecklistKey('u2', 't1'): '{"template":"general","entries":[]}',
        tripZoneKey('u1', 't1'): 'Asia/Tokyo',
        tripZoneKey('u2', 't1'): 'Asia/Tokyo',
        lostPhoneCardKey('u1'): 'enc1:AAAA',
        lostPhoneCardKey('u2'): 'enc1:AAAA',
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
    expect(prefs.containsKey(leaveChecklistKey('u1', 't1')), isFalse);
    expect(prefs.containsKey(leaveChecklistKey('u1', 't2')), isFalse);
    expect(prefs.containsKey(tripZoneKey('u1', 't1')), isFalse);
    expect(prefs.containsKey(lostPhoneCardKey('u1')), isFalse);
    expect(prefs.containsKey(leaveChecklistKey('u2', 't1')), isTrue);
    expect(prefs.containsKey(tripZoneKey('u2', 't1')), isTrue);
    expect(prefs.containsKey(lostPhoneCardKey('u2')), isTrue);
    // The home-screen widget is cleared too.
    expect(widgetCalls, contains('clear'));
  });

  test('signing out clears the home-screen widget', () async {
    final paths = installFakePathProvider();
    addTearDown(paths.dispose);
    const channel = MethodChannel('com.packurbag.app/widget');
    final widgetCalls = <String>[];
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      widgetCalls.add(call.method);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    setUpStorage(
      secure: storedTokens(),
      prefs: {'session_user': jsonEncode({'_id': 'u1', 'username': 'asha', 'userEmail': 'asha@example.com'})},
    );
    final container = ProviderContainer(
      overrides: [
        apiClientProvider.overrideWithValue(
          ApiClient.forTesting(adapter: FakeAdapter((o) async => json(200, {'success': true}))),
        ),
      ],
    );
    addTearDown(container.dispose);
    await container.read(authProvider.future);
    await container.read(authProvider.notifier).logout();
    expect(widgetCalls, contains('clear'));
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

    test('signing out and deleting the account clear the check-in timer', () async {
      for (final delete in [false, true]) {
        final (container, _) = await signedInAsU1();
        SharedPreferences.setMockInitialValues({
          ...{for (final k in (await SharedPreferences.getInstance()).getKeys()) k: (await SharedPreferences.getInstance()).get(k)!},
          checkInPrefsKey: '{"deadlineMs":1,"startedMs":0,"minutes":15,"status":"active"}',
        });
        final n = container.read(authProvider.notifier);
        if (delete) {
          await n.deleteAccount(password: 'x');
        } else {
          await n.logout();
        }
        expect((await SharedPreferences.getInstance()).containsKey(checkInPrefsKey), isFalse);
      }
    });
    test('signing out keeps the saved trips for the next sign-in', () async {
      final (container, paths) = await signedInAsU1();

      await container.read(authProvider.notifier).logout();

      expect(container.read(authProvider).value, isNull);
      expect(cacheFile(paths, 'u1').existsSync(), isTrue);
    });
  });
  test("deleting the account clears its payment request notices and seen statuses, not other accounts'", () async {
    final paths = installFakePathProvider();
    addTearDown(paths.dispose);
    setUpStorage(
      secure: storedTokens(),
      prefs: {
        'session_user': jsonEncode({'_id': 'u1', 'username': 'asha', 'userEmail': 'asha@example.com'}),
        SplitRequestSeenStore.key('u1'): '{"r1":"pending"}',
        SplitRequestSeenStore.key('u2'): '{"r2":"pending"}',
      },
    );
    final notifications = RecordingNotifications();
    final container = ProviderContainer(
      overrides: [
        apiClientProvider.overrideWithValue(
          ApiClient.forTesting(adapter: FakeAdapter((o) async => json(200, {'success': true}))),
        ),
        notificationServiceProvider.overrideWithValue(notifications),
      ],
    );
    addTearDown(container.dispose);
    await container.read(authProvider.future);
    await container.read(authProvider.notifier).deleteAccount(password: 'x');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(SplitRequestSeenStore.key('u1')), isFalse);
    expect(prefs.getString(SplitRequestSeenStore.key('u2')), '{"r2":"pending"}');
    expect(notifications.cancelAllCalls, 1);
  });
}
