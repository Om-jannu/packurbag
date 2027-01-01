
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/api_client.dart';
import 'package:packurbag/models/user.dart';
import 'package:packurbag/providers/auth_provider.dart';
import 'package:packurbag/providers/forced_update_provider.dart';
import 'package:packurbag/providers/repository_providers.dart';
import 'package:packurbag/providers/split_request_providers.dart';
import 'package:packurbag/providers/update_providers.dart';

import '../helpers/fake_api.dart';
import '../helpers/fake_notifications.dart';
import '../helpers/split_request_fixtures.dart';

class _SignedIn extends AuthNotifier {
  @override
  Future<User?> build() async => const User(id: 'u2', username: 'bob', userEmail: 'b@c.d');
}

class _SignedOut extends AuthNotifier {
  @override
  Future<User?> build() async => null;
}

class _Blocked extends ForcedUpdateController {
  @override
  ForcedUpdateState build() => const ForcedUpdateState(blocked: true);
}

void main() {
  late FakeAdapter adapter;
  late RecordingNotifications notifications;
  var now = DateTime.utc(2030, 1, 1, 12);
  var failList = false;

  ProviderContainer make({bool signedIn = true, bool blocked = false}) {
    setUpStorage(secure: storedTokens());
    failList = false;
    notifications = RecordingNotifications();
    adapter = FakeAdapter((o) async {
      if (o.path == '/split-requests') {
        if (failList) return json(500, {'success': false, 'message': 'boom'});
        return json(200, {
          'success': true,
          'data': [requestJson(updatedAt: '2030-01-01T11:00:00.000Z')],
        });
      }
      return json(200, {'success': true});
    });
    final c = ProviderContainer(overrides: [
      apiClientProvider.overrideWithValue(ApiClient.forTesting(adapter: adapter)),
      authProvider.overrideWith(signedIn ? _SignedIn.new : _SignedOut.new),
      if (blocked) forcedUpdateProvider.overrideWith(_Blocked.new),
      installedVersionProvider.overrideWith((ref) async => '1.6.0'),
      notificationServiceProvider.overrideWithValue(notifications),
      splitRequestRefreshClockProvider.overrideWithValue(() => now),
    ]);
    addTearDown(c.dispose);
    return c;
  }

  Future<void> refresh(ProviderContainer c) async {
    await c.read(authProvider.future);
    await c.read(splitRequestRefreshProvider.notifier).refresh();
  }

  setUp(() => now = DateTime.utc(2030, 1, 1, 12));

  group('throttled refresh', () {
    test('loads once and notifies the payer, then waits ten minutes', () async {
      final c = make();
      await refresh(c);
      expect(adapter.to('/split-requests'), hasLength(1));
      expect(adapter.to('/split-requests').single.query, {'limit': 50});
      expect(notifications.notices, hasLength(1));
      // Inside ten minutes nothing happens.
      now = now.add(const Duration(minutes: 9));
      await refresh(c);
      expect(adapter.to('/split-requests'), hasLength(1));
      // After ten minutes it asks again (the same status is not announced twice).
      now = now.add(const Duration(minutes: 2));
      await refresh(c);
      expect(adapter.to('/split-requests'), hasLength(2));
      expect(notifications.notices, hasLength(1));
    });

    test('does nothing when signed out', () async {
      final c = make(signedIn: false);
      await refresh(c);
      expect(adapter.to('/split-requests'), isEmpty);
    });

    test('does nothing while the forced update screen blocks the app', () async {
      final c = make(blocked: true);
      await refresh(c);
      expect(adapter.to('/split-requests'), isEmpty);
    });

    test('fails silently', () async {
      final c = make();
      failList = true;
      await refresh(c);
      expect(adapter.to('/split-requests'), hasLength(1));
      expect(notifications.notices, isEmpty);
    });
  });

  group('conversation requests', () {
    const key = (userId: 'u2', otherUserId: 'u1');

    test('makes no request without cards, and none once every card is settled', () async {
      final c = make();
      final sub = c.listen(conversationRequestsProvider(key), (_, _) {});
      addTearDown(sub.close);
      final n = c.read(conversationRequestsProvider(key).notifier);
      expect(await n.refreshIfNeeded({}), isNull);
      expect(adapter.to('/split-requests'), isEmpty);

      adapter.handler = (o) async => json(200, {
            'success': true,
            'data': [requestJson(status: 'confirmed')],
          });
      // First time: the card has not been loaded, so it loads once.
      expect(await n.refreshIfNeeded({'0123456789abcdef01234567'}), isTrue);
      expect(adapter.to('/split-requests'), hasLength(1));
      expect(adapter.to('/split-requests').single.query['withUser'], 'u1');
      // Settled and known: no more requests.
      expect(await n.refreshIfNeeded({'0123456789abcdef01234567'}), isNull);
      expect(adapter.to('/split-requests'), hasLength(1));
    });

    test('an open card keeps refreshing with the updatedAfter cursor and reports changes', () async {
      final c = make();
      final sub = c.listen(conversationRequestsProvider(key), (_, _) {});
      addTearDown(sub.close);
      final n = c.read(conversationRequestsProvider(key).notifier);
      const id = '0123456789abcdef01234567';
      adapter.handler = (o) async => json(200, {'success': true, 'data': [requestJson()]});
      expect(await n.refreshIfNeeded({id}), isTrue);
      // Nothing new on the server.
      adapter.handler = (o) async => json(200, {'success': true, 'data': []});
      expect(await n.refreshIfNeeded({id}), isFalse);
      expect(adapter.to('/split-requests').last.query['updatedAfter'], '2030-01-01T10:00:00.000Z');
      // The requester confirmed in the meantime.
      adapter.handler = (o) async => json(200, {
            'success': true,
            'data': [requestJson(status: 'confirmed', updatedAt: '2030-01-01T12:00:00.000Z')],
          });
      expect(await n.refreshIfNeeded({id}), isTrue);
      expect(c.read(conversationRequestsProvider(key)).byId[id]!.isOpen, isFalse);
      // Now settled: no more calls.
      final calls = adapter.to('/split-requests').length;
      expect(await n.refreshIfNeeded({id}), isNull);
      expect(adapter.to('/split-requests'), hasLength(calls));
    });

    test('a card the server no longer has is marked removed', () async {
      final c = make();
      final sub = c.listen(conversationRequestsProvider(key), (_, _) {});
      addTearDown(sub.close);
      final n = c.read(conversationRequestsProvider(key).notifier);
      adapter.handler = (o) async {
        if (o.path == '/split-requests') return json(200, {'success': true, 'data': []});
        return json(404, {'success': false, 'message': 'Request not found'});
      };
      await n.refreshIfNeeded({'0123456789abcdef01234567'});
      final state = c.read(conversationRequestsProvider(key));
      expect(state.removed, {'0123456789abcdef01234567'});
      expect(state.byId, isEmpty);
      expect(state.loaded, isTrue);
    });

    test('a failed refresh keeps what is on screen', () async {
      final c = make();
      final sub = c.listen(conversationRequestsProvider(key), (_, _) {});
      addTearDown(sub.close);
      final n = c.read(conversationRequestsProvider(key).notifier);
      adapter.handler = (o) async => json(200, {'success': true, 'data': [requestJson()]});
      await n.refreshIfNeeded({'0123456789abcdef01234567'});
      adapter.handler = (o) async => json(500, {'success': false, 'message': 'boom'});
      expect(await n.refreshIfNeeded({'0123456789abcdef01234567'}), isFalse);
      expect(c.read(conversationRequestsProvider(key)).byId, hasLength(1));
    });
  });

  test('openRequestCount counts open requests only', () {
    expect(
      openRequestCount([makeRequest(), makeRequest(status: 'paid_claimed'), makeRequest(status: 'confirmed')]),
      2,
    );
  });
}
