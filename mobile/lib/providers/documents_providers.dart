import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/repositories/documents_repository.dart';
import '../models/travel_document.dart';
import '../services/notification_service.dart';
import 'repository_providers.dart';

/// Local-only travel documents for a trip. Keyed by (userId, tripId).
final documentsProvider = FutureProvider.family<List<TravelDocument>,
    ({String userId, String tripId})>((ref, ids) {
  return ref
      .watch(documentsRepositoryProvider)
      .fetchDocuments(userId: ids.userId, tripId: ids.tripId);
});

/// All of a user's travel documents across every trip.
final allDocumentsProvider =
    FutureProvider.family<List<TravelDocument>, String>((ref, userId) {
  return ref.watch(documentsRepositoryProvider).fetchAllDocuments(userId: userId);
});

/// Brings the phone's expiry reminders in line with the saved documents. Never
/// throws: a reminder problem must not fail the save that triggered it.
Future<void> refreshDocumentReminders({
  required DocumentsRepository documents,
  required NotificationService notifications,
  required String userId,
}) async {
  try {
    await notifications.rescheduleDocumentReminders(
      await documents.fetchAllDocuments(userId: userId),
    );
  } on Object {
    // Reminders are best effort.
  }
}
