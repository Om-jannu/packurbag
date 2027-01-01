import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/split_models.dart';
import '../services/upi_pay_service.dart';
import 'repository_providers.dart';

/// The named people and splits of one trip, read from the phone. Call
/// `ref.invalidate` after changing them through the repository.
final tripSplitProvider =
    FutureProvider.family<TripSplit, ({String userId, String tripId})>((ref, ids) {
  return ref.watch(splitRepositoryProvider).load(userId: ids.userId, tripId: ids.tripId);
});

/// The user's own UPI id for pay links in shared summaries, saved on this phone.
final splitUpiIdProvider = FutureProvider.family<String?, String>((ref, userId) {
  return ref.watch(splitRepositoryProvider).loadUpiId(userId: userId);
});

/// Opens the user's own UPI app with a pay link. Overridden in tests.
final upiPayServiceProvider = Provider<UpiPayService>((ref) => const UpiPayService());
