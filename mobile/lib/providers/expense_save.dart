import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../data/trip_edits.dart';
import 'budget_alert_provider.dart';
import 'expense_receipts_providers.dart';
import 'repository_providers.dart';
import 'trip_providers.dart';

/// What [saveNewExpense] did. [receiptError] is set when the expense was saved
/// but attaching its receipt photo failed (the expense itself is kept).
class SavedExpense {
  const SavedExpense({required this.id, this.receiptError});

  final String id;
  final String? receiptError;
}

/// Saves a new expense the way the expense form does: on the server, then the
/// receipt photos (kept encrypted on the phone), then the local trip, then the
/// budget alert check. Throws the repository's AppException if the expense
/// itself could not be saved, before anything local is changed.
///
/// [date] is stored as given (the form passes noon of the chosen day).
Future<SavedExpense> saveNewExpense(
  WidgetRef ref, {
  required String userId,
  required String tripId,
  required String title,
  required double amount,
  required String currency,
  required String category,
  required DateTime date,
  List<XFile> receipts = const [],
  ScaffoldMessengerState? messenger,
}) async {
  final created = await ref.read(expenseRepositoryProvider).addExpense(
        userId: userId,
        tripId: tripId,
        title: title,
        amount: amount,
        currency: currency,
        category: category,
        date: date,
      );
  String? receiptError;
  if (receipts.isNotEmpty) {
    try {
      await ref.read(expenseReceiptsRepositoryProvider).saveReceiptPhotos(
            userId: userId,
            expenseId: created.id,
            existingPhotoPaths: const [],
            newPhotos: receipts,
          );
    } catch (_) {
      receiptError = 'Expense saved, but attaching the screenshot failed.';
    }
  }
  ref.read(tripsProvider(userId).notifier).updateTripLocally(tripId, (t) => addExpense(t, created));
  ref.invalidate(expenseReceiptsProvider((userId: userId, expenseId: created.id)));
  if (messenger != null) {
    unawaited(ref.read(budgetAlertServiceProvider).checkAndAnnounce(
          userId: userId,
          tripId: tripId,
          messenger: messenger,
        ));
  }
  return SavedExpense(id: created.id, receiptError: receiptError);
}
