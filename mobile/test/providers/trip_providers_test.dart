import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/api_client.dart';
import 'package:packurbag/data/app_exception.dart';
import 'package:packurbag/data/repositories/trips_cache_repository.dart';
import 'package:packurbag/models/trip.dart';
import 'package:packurbag/providers/repository_providers.dart';
import 'package:packurbag/providers/trip_providers.dart';

import '../helpers/fake_api.dart';
import '../helpers/fake_path_provider.dart';

Trip _trip(String id, {String title = 'Goa'}) => Trip(
      id: id,
      title: title,
      destination: 'Goa',
      startDate: DateTime.utc(2025, 1, 1),
      endDate: DateTime.utc(2025, 1, 5),
    );

ResponseBody _tripsResponse(List<Trip> trips) =>
    json(200, {'success': true, 'data': trips.map((t) => t.toJson()).toList()});

/// Waits (in real time) until [done] holds, for background refreshes.
Future<void> _until(bool Function() done) async {
  for (var i = 0; i < 200 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
  expect(done(), isTrue, reason: 'timed out waiting');
}

void main() {
  late FakePathProvider paths;
  late FakeAdapter adapter;
  late ProviderContainer container;

  setUp(() {
    paths = installFakePathProvider();
    setUpStorage(secure: storedTokens());
    adapter = FakeAdapter((o) async => _tripsResponse([_trip('t1')]));
    container = ProviderContainer(
      overrides: [
        apiClientProvider.overrideWithValue(ApiClient.forTesting(adapter: adapter)),
      ],
    );
  });
  tearDown(() {
    container.dispose();
    paths.dispose();
  });

  File cacheFile(String userId) => File('${paths.documents.path}/trips_cache/$userId.json');
  List<String> cachedTitles(String userId) =>
      ((jsonDecode(cacheFile(userId).readAsStringSync()) as Map)['trips'] as List)
          .map((t) => (t as Map)['title'] as String)
          .toList();
  TripsFreshness freshness(String userId) => container.read(tripsFreshnessProvider(userId));

  test('with no saved copy it downloads the trips and saves them', () async {
    final trips = await container.read(tripsProvider('u1').future);

    expect(trips, [_trip('t1')]);
    expect(adapter.to('/trips'), hasLength(1));
    expect(cachedTitles('u1'), ['Goa']);
    expect(freshness('u1').fromCache, isFalse);
    expect(freshness('u1').lastUpdated, isNotNull);
  });

  test('with a saved copy it shows that first, then the downloaded list', () async {
    await container.read(tripsCacheRepositoryProvider).write('u1', [_trip('t1', title: 'Old')]);
    adapter.handler = (o) async => _tripsResponse([_trip('t1', title: 'New')]);

    final first = await container.read(tripsProvider('u1').future);
    expect(first.single.title, 'Old');
    expect(freshness('u1').fromCache, isTrue);

    await _until(() => container.read(tripsProvider('u1')).value?.single.title == 'New');
    expect(freshness('u1').fromCache, isFalse);
    expect(freshness('u1').refreshing, isFalse);
    await _until(() => cachedTitles('u1').single == 'New');
  });

  test('offline with a saved copy it keeps the copy and says why', () async {
    final savedAt = DateTime.utc(2025, 3, 1, 8);
    await container
        .read(tripsCacheRepositoryProvider)
        .write('u1', [_trip('t1', title: 'Saved')], now: savedAt);
    adapter.handler = unreachable;

    final first = await container.read(tripsProvider('u1').future);
    expect(first.single.title, 'Saved');

    await _until(() => freshness('u1').refreshFailure != null);
    expect(freshness('u1').refreshFailure, AppErrorKind.offline);
    expect(freshness('u1').lastUpdated, savedAt);
    expect(freshness('u1').fromCache, isTrue);
    expect(container.read(tripsProvider('u1')).value?.single.title, 'Saved');
  });

  test('offline with no saved copy it is an error', () async {
    adapter.handler = unreachable;

    // Watched rather than awaited: Riverpod keeps retrying a failed
    // provider, and its future stays pending while it does.
    container.listen(tripsProvider('u1'), (_, _) {});
    await _until(() => container.read(tripsProvider('u1')).hasError);
    final error = container.read(tripsProvider('u1')).error;
    expect(error, isA<AppException>().having((e) => e.kind, 'kind', AppErrorKind.offline));
    expect(cacheFile('u1').existsSync(), isFalse);
  });

  test('updateTripLocally patches the list and the copy without downloading again', () async {
    await container.read(tripsProvider('u1').future);

    container
        .read(tripsProvider('u1').notifier)
        .updateTripLocally('t1', (t) => t.copyWith(title: 'Edited'));

    expect(container.read(tripsProvider('u1')).value?.single.title, 'Edited');
    await _until(() => cachedTitles('u1').single == 'Edited');
    expect(adapter.to('/trips'), hasLength(1));
  });

  test('removeTripLocally drops the trip from the list and the copy', () async {
    adapter.handler = (o) async => _tripsResponse([_trip('t1'), _trip('t2', title: 'Rome')]);
    await container.read(tripsProvider('u1').future);

    container.read(tripsProvider('u1').notifier).removeTripLocally('t1');

    expect(container.read(tripsProvider('u1')).value?.map((t) => t.id), ['t2']);
    await _until(() => cachedTitles('u1').length == 1);
    expect(adapter.to('/trips'), hasLength(1));
  });

  test('a download that started before a local edit does not undo it', () async {
    await container.read(tripsProvider('u1').future);
    final stale = Completer<ResponseBody>();
    adapter.handler = (o) => stale.future;
    final refresh = container.read(tripsProvider('u1').notifier).refresh();
    await _until(() => adapter.to('/trips').length == 2);

    container
        .read(tripsProvider('u1').notifier)
        .updateTripLocally('t1', (t) => t.copyWith(title: 'Edited'));
    adapter.handler = (o) async => _tripsResponse([_trip('t1', title: 'Edited')]);
    stale.complete(_tripsResponse([_trip('t1')]));
    await refresh;

    expect(container.read(tripsProvider('u1')).value?.single.title, 'Edited');
    expect(adapter.to('/trips'), hasLength(3));
  });

  test('an add during a running refresh still shows the new item', () async {
    await container.read(tripsProvider('u1').future);
    // A refresh whose GET the server answered before the add was saved.
    final stale = Completer<ResponseBody>();
    adapter.handler = (o) => stale.future;
    final running = container.read(tripsProvider('u1').notifier).refresh();
    await _until(() => adapter.to('/trips').length == 2);

    adapter.handler = (o) async => _tripsResponse([_trip('t1'), _trip('t2', title: 'Rome')]);
    final afterAdd = container.read(tripsProvider('u1').notifier).refresh(afterWrite: true);
    stale.complete(_tripsResponse([_trip('t1')]));
    await Future.wait([running, afterAdd]);

    expect(container.read(tripsProvider('u1')).value?.map((t) => t.id), ['t1', 't2']);
    expect(adapter.to('/trips'), hasLength(3));
    await _until(() => cachedTitles('u1').length == 2);
  });

  test('an add while a refresh is saving still shows the new item', () async {
    final cache = _GatedTripsCache();
    final gated = ProviderContainer(
      overrides: [
        apiClientProvider.overrideWithValue(ApiClient.forTesting(adapter: adapter)),
        tripsCacheRepositoryProvider.overrideWithValue(cache),
      ],
    );
    addTearDown(gated.dispose);
    await gated.read(tripsProvider('u1').future);
    // The refresh's download finishes, then its save is held open.
    cache.gate = Completer<void>();
    final running = gated.read(tripsProvider('u1').notifier).refresh();
    await _until(() => cache.waiting);
    adapter.handler = (o) async => _tripsResponse([_trip('t1'), _trip('t2', title: 'Rome')]);
    final afterAdd = gated.read(tripsProvider('u1').notifier).refresh(afterWrite: true);
    final gate = cache.gate!;
    cache.gate = null;
    gate.complete();
    await Future.wait([running, afterAdd]);
    expect(gated.read(tripsProvider('u1')).value?.map((t) => t.id), ['t1', 't2']);
    expect(adapter.to('/trips'), hasLength(3));
  });

  test('a patch for a trip not in the list downloads again even mid-refresh', () async {
    await container.read(tripsProvider('u1').future);
    final stale = Completer<ResponseBody>();
    adapter.handler = (o) => stale.future;
    final running = container.read(tripsProvider('u1').notifier).refresh();
    await _until(() => adapter.to('/trips').length == 2);
    adapter.handler = (o) async => _tripsResponse([_trip('t1'), _trip('t2', title: 'Rome')]);
    // t2 was just saved on the server but isn't in the list yet.
    container
        .read(tripsProvider('u1').notifier)
        .updateTripLocally('t2', (t) => t.copyWith(title: 'Rome'));
    stale.complete(_tripsResponse([_trip('t1')]));
    await running;
    expect(container.read(tripsProvider('u1')).value?.map((t) => t.id), ['t1', 't2']);
    expect(adapter.to('/trips'), hasLength(3));
  });

  test('a failed refresh after a fresh download is recorded for the chip', () async {
    await container.read(tripsProvider('u1').future);
    adapter.handler = unreachable;

    await container.read(tripsProvider('u1').notifier).refresh(afterWrite: true);

    expect(freshness('u1').fromCache, isFalse);
    expect(freshness('u1').refreshFailure, AppErrorKind.offline);
    expect(container.read(tripsProvider('u1')).value?.single.id, 't1');
  });

  test("another account never sees the first account's copy", () async {
    await container.read(tripsCacheRepositoryProvider).write('u1', [_trip('t1', title: 'Mine')]);
    adapter.handler = (o) async => _tripsResponse([]);

    final trips = await container.read(tripsProvider('u2').future);

    expect(trips, isEmpty);
    expect(freshness('u2').fromCache, isFalse);
    expect(cacheFile('u1').existsSync(), isTrue);
  });
}

/// Holds a save open while [gate] is set, to land a change mid-save.
class _GatedTripsCache extends TripsCacheRepository {
  Completer<void>? gate;
  bool waiting = false;

  @override
  Future<void> write(String userId, List<Trip> trips, {DateTime? now}) async {
    final g = gate;
    if (g != null) {
      waiting = true;
      await g.future;
      waiting = false;
    }
    return super.write(userId, trips, now: now);
  }
}
