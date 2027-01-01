import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/split_models.dart';
import 'repository_providers.dart';

/// The named people and splits of one trip, read from the phone. Call
/// `ref.invalidate` after changing them through the repository.
final tripSplitProvider =
    FutureProvider.family<TripSplit, ({String userId, String tripId})>((ref, ids) {
  return ref.watch(splitRepositoryProvider).load(userId: ids.userId, tripId: ids.tripId);
});
