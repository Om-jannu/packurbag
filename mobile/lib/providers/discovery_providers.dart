import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/blocked_traveler.dart';
import '../models/nearby_traveler.dart';
import '../models/traveler_message.dart';
import 'auth_provider.dart';
import 'repository_providers.dart';

/// Nearby discoverable travelers for the current user. Screens refresh via
/// `ref.invalidate(nearbyTravelersProvider(userId))` (e.g. a pull-to-refresh
/// or a periodic timer while the screen is open).
final nearbyTravelersProvider =
    FutureProvider.family<List<NearbyTraveler>, String>((ref, userId) {
  return ref.watch(discoveryRepositoryProvider).fetchNearbyTravelers(userId: userId);
});

/// A 1:1 conversation, keyed by the *other* user's id. Polled on a timer by
/// the chat screen while open (see TravelerChatScreen and
/// ChatPollController) rather than a websocket, to stay consistent with the
/// rest of the app's plain-REST data layer. Each poll only asks for messages
/// newer than the last one received, so a quiet chat downloads almost
/// nothing. Disposed when the chat screen closes.
final conversationProvider = AsyncNotifierProvider.autoDispose
    .family<ConversationNotifier, List<TravelerMessage>, ({String userId, String otherUserId})>(
  ConversationNotifier.new,
);

class ConversationNotifier extends AsyncNotifier<List<TravelerMessage>> {
  ConversationNotifier(this.ids);

  final ({String userId, String otherUserId}) ids;

  /// The newest createdAt the server has sent. Only server data moves it,
  /// never a message sent from this phone: the other person may have sent
  /// one a moment before ours, and polling from our message's time would
  /// skip theirs.
  DateTime? _cursor;

  @override
  Future<List<TravelerMessage>> build() async {
    _cursor = null;
    final messages = await _fetch();
    _advanceCursor(messages);
    return messages;
  }

  Future<List<TravelerMessage>> _fetch({DateTime? after}) => ref
      .read(messageRepositoryProvider)
      .fetchConversation(userId: ids.userId, otherUserId: ids.otherUserId, after: after);

  void _advanceCursor(List<TravelerMessage> messages) {
    for (final m in messages) {
      final cursor = _cursor;
      if (cursor == null || m.createdAt.isAfter(cursor)) _cursor = m.createdAt;
    }
  }

  /// Fetches messages newer than the last one received and merges them in.
  /// Returns whether anything new arrived, which the poll controller uses to
  /// decide how long to wait, or null when skipped because the first load
  /// is still running. A failed poll returns false and leaves the
  /// messages on screen: a dropped connection shouldn't replace the chat
  /// with an error.
  Future<bool?> poll() async {
    final current = state.value;
    // The first load is still running (a cold server can take a minute), so
    // a full fetch now would download the same messages twice.
    if (current == null && state.isLoading && !state.hasError) return null;
    try {
      if (current == null) {
        // The first load failed; try a full fetch.
        final messages = await _fetch();
        if (!ref.mounted) return false;
        _advanceCursor(messages);
        state = AsyncData(messages);
        return messages.isNotEmpty;
      }
      // An empty chat has no cursor, so ask for everything (still tiny).
      final fetched = await _fetch(after: _cursor);
      if (!ref.mounted) return false;
      _advanceCursor(fetched);
      final latest = state.value ?? current;
      final merged = _merge(latest, fetched);
      if (merged.length == latest.length) return false;
      state = AsyncData(merged);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Shows a message just sent from this phone without downloading the
  /// conversation again. Leaves the cursor alone (see [_cursor]); the next
  /// poll may return the same message, and the merge drops the duplicate.
  void addSent(TravelerMessage message) {
    final current = state.value;
    if (current == null) return;
    state = AsyncData(_merge(current, [message]));
  }

  static List<TravelerMessage> _merge(
    List<TravelerMessage> current,
    List<TravelerMessage> incoming,
  ) {
    final known = {for (final m in current) m.id};
    final added = incoming.where((m) => known.add(m.id)).toList();
    if (added.isEmpty) return current;
    return [...current, ...added]..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  }
}

/// Travelers the signed-in user has blocked (Profile → Blocked travelers).
/// Invalidate it after blocking or unblocking. Re-fetched when the signed-in
/// user changes.
final blockedTravelersProvider = FutureProvider<List<BlockedTraveler>>((ref) async {
  final userId = ref.watch(authProvider.select((auth) => auth.value?.id));
  if (userId == null) return const [];
  return ref.watch(safetyRepositoryProvider).fetchBlockedTravelers();
});
