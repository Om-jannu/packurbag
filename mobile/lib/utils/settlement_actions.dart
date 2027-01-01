import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../components/action_snack_bar.dart';
import '../data/split_models.dart';
import '../providers/repository_providers.dart';
import '../providers/split_providers.dart';

/// Writes a payment into the trip's ledger and offers Undo. The record is the
/// user's own note: nothing here checks that money moved.
Future<void> recordSettlement(
  BuildContext context,
  WidgetRef ref, {
  required String userId,
  required String tripId,
  required String fromId,
  required String toId,
  required int amountMinor,
  required String currency,
  required DateTime date,
  String? note,
  SettlementSource source = SettlementSource.manual,
}) async {
  final repo = ref.read(splitRepositoryProvider);
  final ids = (userId: userId, tripId: tripId);
  final added = await repo.addSettlement(
    userId: userId,
    tripId: tripId,
    fromId: fromId,
    toId: toId,
    amountMinor: amountMinor,
    currency: currency,
    date: date,
    note: note,
    source: source,
  );
  ref.invalidate(tripSplitProvider(ids));
  if (!context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  final record = added.settlement;
  if (record == null) {
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        const SnackBar(content: Text('Could not record the payment (up to $maxSettlements per trip).')),
      );
    return;
  }
  showActionSnackBar(
    messenger,
    message: 'Payment recorded',
    actionLabel: 'Undo',
    onAction: () async {
      await repo.removeSettlement(userId: userId, tripId: tripId, settlementId: record.id);
      ref.invalidate(tripSplitProvider(ids));
    },
  );
}
