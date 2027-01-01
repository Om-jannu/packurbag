import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/app_exception.dart';
import '../models/split_request.dart';
import '../services/split_request_notifier.dart';
import 'auth_provider.dart';
import 'forced_update_provider.dart';
import 'repository_providers.dart';

/// Shows local notices for freshly loaded requests (foreground only).
final splitRequestNotifierProvider = Provider<SplitRequestNotifier>((ref) {
  return SplitRequestNotifier(
    notifications: ref.watch(notificationServiceProvider),
    store: ref.watch(splitRequestSeenStoreProvider),
  );
});

/// Requests sent ('sent') or received ('received') by the user, newest
/// change first. Invalidated when the Requests screen opens, on
/// pull-to-refresh and after a change. Feeds the notice logic, so a change
/// seen here is announced at most once.
final splitRequestsProvider = FutureProvider.family<List<SplitRequest>, ({String userId, String box})>(
  (ref, key) async {
    final list = await ref.watch(splitRequestRepositoryProvider).list(box: key.box, limit: 100);
    unawaited(ref.read(splitRequestNotifierProvider).process(key.userId, list).catchError((_) {}));
    return list;
  },
);

/// The number of open requests that wait for the user's own action (received
/// and pending) plus sent ones waiting for confirmation, for small badges.
int openRequestCount(List<SplitRequest> requests) => requests.where((r) => r.isOpen).length;

/// The requests of one conversation, as the chat cards show them.
class ConversationRequests {
  const ConversationRequests({this.byId = const {}, this.loaded = false, this.removed = const {}});

  final Map<String, SplitRequest> byId;

  /// True once the server has answered at least once.
  final bool loaded;

  /// Ids the server no longer has (expired and deleted, or never existed).
  final Set<String> removed;
}

final conversationRequestsProvider = NotifierProvider.autoDispose
    .family<ConversationRequestsNotifier, ConversationRequests, ({String userId, String otherUserId})>(
  ConversationRequestsNotifier.new,
);

class ConversationRequestsNotifier extends Notifier<ConversationRequests> {
  ConversationRequestsNotifier(this.ids);

  final ({String userId, String otherUserId}) ids;

  DateTime? _cursor;
  bool _inFlight = false;
  final _looked = <String>{};

  @override
  ConversationRequests build() => const ConversationRequests();

  /// Loads or refreshes the requests of this chat, but only when a card on
  /// screen needs it: one that hasn't been loaded yet or is still open. A chat
  /// with no cards, or only settled ones, costs no request. Returns whether
  /// anything changed, null when skipped.
  Future<bool?> refreshIfNeeded(Set<String> cardIds) async {
    if (cardIds.isEmpty || _inFlight) return null;
    final needs = !state.loaded ||
        cardIds.any((id) => !state.byId.containsKey(id) && !state.removed.contains(id)) ||
        cardIds.any((id) => state.byId[id]?.isOpen ?? false);
    if (!needs) return null;
    return refresh(cardIds);
  }

  Future<bool> refresh([Set<String> cardIds = const {}]) async {
    if (_inFlight) return false;
    _inFlight = true;
    try {
      final fetched = await ref.read(splitRequestRepositoryProvider).list(
            withUser: ids.otherUserId,
            updatedAfter: _cursor,
            limit: 100,
          );
      if (!ref.mounted) return false;
      var changed = !state.loaded;
      final next = Map<String, SplitRequest>.of(state.byId);
      for (final r in fetched) {
        if (_cursor == null || r.updatedAt.isAfter(_cursor!)) _cursor = r.updatedAt;
        if (next[r.id] != r) {
          next[r.id] = r;
          changed = true;
        }
      }
      state = ConversationRequests(byId: next, loaded: true, removed: state.removed);
      unawaited(ref.read(splitRequestNotifierProvider).process(ids.userId, fetched).catchError((_) {}));
      // Cards the list did not return (older than the page, or deleted).
      for (final id in cardIds) {
        if (!next.containsKey(id) && _looked.add(id)) {
          changed = await _lookup(id) || changed;
        }
      }
      return changed;
    } catch (_) {
      // A failed poll keeps what is on screen.
      return false;
    } finally {
      _inFlight = false;
    }
  }

  Future<bool> _lookup(String id) async {
    try {
      final r = await ref.read(splitRequestRepositoryProvider).get(id);
      if (!ref.mounted) return false;
      upsert(r);
      return true;
    } on AppException catch (error) {
      if (ref.mounted && error.statusCode == 404) {
        state = ConversationRequests(
          byId: state.byId,
          loaded: state.loaded,
          removed: {...state.removed, id},
        );
        return true;
      }
      return false;
    }
  }

  /// Shows a request just created or changed from this phone.
  void upsert(SplitRequest request) {
    state = ConversationRequests(
      byId: {...state.byId, request.id: request},
      loaded: state.loaded,
      removed: state.removed,
    );
  }
}

/// Changes a request through the server and keeps every list that shows it
/// up to date.
class SplitRequestChanger {
  SplitRequestChanger(this._ref);

  final Ref _ref;

  Future<SplitRequest> transition({
    required String userId,
    required SplitRequest request,
    required SplitRequestAction action,
  }) async {
    final updated = await _ref.read(splitRequestRepositoryProvider).transition(request.id, action);
    _didChange(userId, updated);
    return updated;
  }

  /// Loads the request again after a failed change, so the screen shows what
  /// the server has. Never throws.
  Future<void> reload(String userId, String requestId) async {
    try {
      final latest = await _ref.read(splitRequestRepositoryProvider).get(requestId);
      _didChange(userId, latest);
    } catch (_) {
      // Keep what is on screen.
    }
  }

  /// Call after creating a request.
  void created(String userId, SplitRequest request) => _didChange(userId, request);

  void _didChange(String userId, SplitRequest updated) {
    final otherId = updated.requesterId == userId ? updated.payerId : updated.requesterId;
    final key = (userId: userId, otherUserId: otherId);
    if (_ref.exists(conversationRequestsProvider(key))) {
      _ref.read(conversationRequestsProvider(key).notifier).upsert(updated);
    }
    _ref.invalidate(splitRequestsProvider((userId: userId, box: 'sent')));
    _ref.invalidate(splitRequestsProvider((userId: userId, box: 'received')));
    // Marks the new status as seen, so it is never announced back.
    unawaited(_ref.read(splitRequestNotifierProvider).process(userId, [updated]).catchError((_) {}));
  }
}

final splitRequestActionsProvider = Provider<SplitRequestChanger>((ref) => SplitRequestChanger(ref));

/// The clock for the refresh throttle. Replaced in tests.
final splitRequestRefreshClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// At least this long between two throttled refreshes.
const splitRequestRefreshEvery = Duration(minutes: 10);

final splitRequestRefreshProvider =
    NotifierProvider<SplitRequestRefresher, DateTime?>(SplitRequestRefresher.new);

/// One light refresh of the user's requests when the app starts or resumes,
/// at most once every ten minutes, so an incoming request is noticed even if
/// the chat isn't open. Runs only while the app is open; there is no timer
/// and no background work. Never throws.
class SplitRequestRefresher extends Notifier<DateTime?> {
  bool _running = false;

  @override
  DateTime? build() => null;

  Future<void> refresh() async {
    if (_running) return;
    final userId = ref.read(authProvider).value?.id;
    if (userId == null) return;
    // The forced-update screen must not be bypassed by background requests.
    if (ref.read(forcedUpdateProvider).blocked) return;
    final now = ref.read(splitRequestRefreshClockProvider)();
    final last = state;
    if (last != null && !now.isBefore(last) && now.difference(last) < splitRequestRefreshEvery) return;
    _running = true;
    state = now;
    try {
      final list = await ref.read(splitRequestRepositoryProvider).list(limit: 50);
      await ref.read(splitRequestNotifierProvider).process(userId, list);
    } catch (_) {
      // Failing silently: the next open tries again.
    } finally {
      _running = false;
    }
  }
}
