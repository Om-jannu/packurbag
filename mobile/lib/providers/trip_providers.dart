import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/app_exception.dart';
import '../models/trip.dart';
import 'repository_providers.dart';

/// All trips for a user, each already containing its nested itinerary,
/// packing list, and expenses — the backend embeds them on the trip
/// subdocument, so there's a single source of truth here.
///
/// Opens from the copy saved on the phone (TripsCacheRepository) when there
/// is one and refreshes in the background, so trips show at once and stay
/// readable offline. After a successful edit the screens patch this list
/// with [TripsNotifier.updateTripLocally] instead of downloading every trip
/// again; adds whose response has no data call [TripsNotifier.refresh].
final tripsProvider =
    AsyncNotifierProvider.family<TripsNotifier, List<Trip>, String>(TripsNotifier.new);

/// How current the trips on screen are, for the "Offline · last updated"
/// chip. Kept apart from [tripsProvider] so a failed background refresh can
/// be shown without replacing the trips with an error.
final tripsFreshnessProvider =
    NotifierProvider.family<TripsFreshnessNotifier, TripsFreshness, String>(
  TripsFreshnessNotifier.new,
);

class TripsFreshness {
  const TripsFreshness({
    this.lastUpdated,
    this.fromCache = false,
    this.refreshing = false,
    this.refreshFailure,
  });

  /// When the server last sent this list (for a saved copy, when it was saved).
  final DateTime? lastUpdated;

  /// The list on screen is the saved copy, not yet confirmed by the server.
  final bool fromCache;
  final bool refreshing;

  /// Why the last background refresh failed, or null if it didn't.
  final AppErrorKind? refreshFailure;

  @override
  bool operator ==(Object other) =>
      other is TripsFreshness &&
      other.lastUpdated == lastUpdated &&
      other.fromCache == fromCache &&
      other.refreshing == refreshing &&
      other.refreshFailure == refreshFailure;

  @override
  int get hashCode => Object.hash(lastUpdated, fromCache, refreshing, refreshFailure);
}

class TripsFreshnessNotifier extends Notifier<TripsFreshness> {
  TripsFreshnessNotifier(this.userId);

  final String userId;

  @override
  TripsFreshness build() => const TripsFreshness();

  void set(TripsFreshness value) => state = value;
}

class TripsNotifier extends AsyncNotifier<List<Trip>> {
  TripsNotifier(this.userId);

  final String userId;

  /// Bumped by every local patch and every refresh after a write, so a
  /// refresh that started before the change downloads again instead of
  /// showing the older list it got.
  int _editVersion = 0;
  Future<void>? _refreshing;

  @override
  Future<List<Trip>> build() async {
    final cache = ref.watch(tripsCacheRepositoryProvider);
    final repository = ref.watch(tripRepositoryProvider);
    final cached = await cache.read(userId);
    if (!ref.mounted) return cached?.trips ?? const [];
    if (cached != null) {
      // Only after the await above: Riverpod doesn't allow changing another
      // provider while this one is still building synchronously.
      _setFreshness(TripsFreshness(
        lastUpdated: cached.savedAt,
        fromCache: true,
        refreshing: true,
      ));
      // Runs once build has returned, so the saved copy shows first.
      unawaited(Future<void>.delayed(Duration.zero, refresh));
      return cached.trips;
    }
    final trips = await repository.fetchTrips(userId);
    final now = DateTime.now();
    await cache.write(userId, trips, now: now);
    if (ref.mounted) _setFreshness(TripsFreshness(lastUpdated: now));
    return trips;
  }

  /// Downloads the trips again, keeping the current list on screen while it
  /// runs and if it fails. Calls made while one is running share it.
  ///
  /// Pass [afterWrite] after an add the server has just accepted. A refresh
  /// already running may have been answered before that add, so it has to
  /// download once more or the new item would stay missing.
  Future<void> refresh({bool afterWrite = false}) {
    if (!ref.mounted) return Future.value();
    if (afterWrite) _editVersion++;
    return _refreshing ??= _refresh().whenComplete(() => _refreshing = null);
  }

  Future<void> _refresh() async {
    while (true) {
      final version = _editVersion;
      final before = _freshness;
      // Keeps the last failure until this attempt ends, so a retry from the
      // chip shows "Updating…" instead of the chip vanishing.
      _setFreshness(TripsFreshness(
        lastUpdated: before.lastUpdated,
        fromCache: before.fromCache,
        refreshing: true,
        refreshFailure: before.refreshFailure,
      ));
      try {
        final trips = await ref.read(tripRepositoryProvider).fetchTrips(userId);
        // Riverpod 3 replaces the notifier when the provider rebuilds.
        if (!ref.mounted) return;
        // A local patch landed while downloading, and this list may predate
        // it, so download again rather than undo the patch on screen.
        if (_editVersion != version) continue;
        final now = DateTime.now();
        state = AsyncData(trips);
        _setFreshness(TripsFreshness(lastUpdated: now));
        await ref.read(tripsCacheRepositoryProvider).write(userId, trips, now: now);
        if (!ref.mounted) return;
        // An add (which shares this refresh) or a local patch landed while
        // this saved, and the list above may predate it, so download again.
        if (_editVersion != version) continue;
        return;
      } catch (error, stack) {
        if (!ref.mounted) return;
        final current = _freshness;
        _setFreshness(TripsFreshness(
          lastUpdated: current.lastUpdated,
          fromCache: current.fromCache,
          refreshFailure: error is AppException ? error.kind : AppErrorKind.other,
        ));
        if (!state.hasValue) state = AsyncError(error, stack);
        return;
      }
    }
  }

  /// Applies a change the server has already accepted to one trip, on screen
  /// and in the saved copy, without downloading every trip again. Set
  /// synchronously, so the caller can close its sheet right after.
  void updateTripLocally(String tripId, Trip Function(Trip trip) change) {
    final trips = state.value;
    if (trips == null || !trips.any((trip) => trip.id == tripId)) {
      // The server has already accepted this change, so a refresh that is
      // already running may predate it.
      unawaited(refresh(afterWrite: true));
      return;
    }
    _applyLocally([
      for (final trip in trips) trip.id == tripId ? change(trip) : trip,
    ]);
  }

  void removeTripLocally(String tripId) {
    final trips = state.value;
    if (trips == null || !trips.any((trip) => trip.id == tripId)) {
      // The server has already accepted this change, so a refresh that is
      // already running may predate it.
      unawaited(refresh(afterWrite: true));
      return;
    }
    _applyLocally([
      for (final trip in trips)
        if (trip.id != tripId) trip,
    ]);
  }

  void _applyLocally(List<Trip> trips) {
    _editVersion++;
    state = AsyncData(trips);
    // Saved with the time of the last download, not now: the other trips in
    // the copy are only as current as that download.
    unawaited(ref
        .read(tripsCacheRepositoryProvider)
        .write(userId, trips, now: _freshness.lastUpdated));
  }

  TripsFreshness get _freshness => ref.read(tripsFreshnessProvider(userId));

  void _setFreshness(TripsFreshness value) =>
      ref.read(tripsFreshnessProvider(userId).notifier).set(value);
}
