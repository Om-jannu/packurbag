import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../data/api_client.dart';
import '../data/entry_checklist.dart';
import '../data/leave_checklist.dart';
import '../data/local_vault.dart';
import '../data/split_repository.dart';
import '../data/trip_zone.dart';
import '../data/repositories/account_repository.dart';
import '../data/repositories/ai_repository.dart';
import '../data/repositories/auth_repository.dart';
import '../data/repositories/currency_repository.dart';
import '../data/repositories/discovery_repository.dart';
import '../data/repositories/documents_repository.dart';
import '../data/repositories/emergency_card_repository.dart';
import '../data/repositories/expense_receipts_repository.dart';
import '../data/repositories/expense_repository.dart';
import '../data/repositories/itinerary_repository.dart';
import '../data/repositories/lost_phone_card_repository.dart';
import '../data/repositories/message_repository.dart';
import '../data/repositories/packing_repository.dart';
import '../data/repositories/safety_repository.dart';
import '../data/repositories/split_request_repository.dart';
import '../data/repositories/trip_repository.dart';
import '../data/repositories/trips_cache_repository.dart';
import '../data/repositories/weather_repository.dart';
import '../services/notification_service.dart';
import '../services/split_request_notifier.dart';
import '../services/text_recognizer_service.dart';
import '../utils/share_service.dart';

final apiClientProvider = Provider<ApiClient>((ref) => ApiClient.instance);

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(ref.watch(apiClientProvider)),
);

final accountRepositoryProvider = Provider<AccountRepository>(
  (ref) => AccountRepository(ref.watch(apiClientProvider)),
);

final tripRepositoryProvider = Provider<TripRepository>(
  (ref) => TripRepository(ref.watch(apiClientProvider)),
);

final itineraryRepositoryProvider = Provider<ItineraryRepository>(
  (ref) => ItineraryRepository(ref.watch(apiClientProvider)),
);

final packingRepositoryProvider = Provider<PackingRepository>(
  (ref) => PackingRepository(ref.watch(apiClientProvider)),
);

final expenseRepositoryProvider = Provider<ExpenseRepository>(
  (ref) => ExpenseRepository(ref.watch(apiClientProvider)),
);

final currencyRepositoryProvider = Provider<CurrencyRepository>(
  (ref) => CurrencyRepository(ref.watch(apiClientProvider)),
);

final weatherRepositoryProvider = Provider<WeatherRepository>(
  (ref) => WeatherRepository(ref.watch(apiClientProvider)),
);

final discoveryRepositoryProvider = Provider<DiscoveryRepository>(
  (ref) => DiscoveryRepository(ref.watch(apiClientProvider)),
);

final messageRepositoryProvider = Provider<MessageRepository>(
  (ref) => MessageRepository(ref.watch(apiClientProvider)),
);

final splitRequestRepositoryProvider = Provider<SplitRequestRepository>(
  (ref) => SplitRequestRepository(ref.watch(apiClientProvider)),
);

/// Which payment request statuses already got a notice, kept on the phone.
final splitRequestSeenStoreProvider = Provider<SplitRequestSeenStore>((ref) => SplitRequestSeenStore());

final localVaultProvider = Provider<LocalVault>((ref) => LocalVault());

final documentsRepositoryProvider = Provider<DocumentsRepository>(
  (ref) => DocumentsRepository(ref.watch(localVaultProvider)),
);

final expenseReceiptsRepositoryProvider = Provider<ExpenseReceiptsRepository>(
  (ref) => ExpenseReceiptsRepository(ref.watch(localVaultProvider)),
);

/// The on-phone copy of each account's trips. Plain JSON on purpose (the
/// owner's decision, see TripsCacheRepository); the privacy page's
/// "Trip data" section describes it.
final tripsCacheRepositoryProvider = Provider<TripsCacheRepository>(
  (ref) => TripsCacheRepository(),
);

final safetyRepositoryProvider = Provider<SafetyRepository>(
  (ref) => SafetyRepository(ref.watch(apiClientProvider)),
);

final aiRepositoryProvider = Provider<AiRepository>(
  (ref) => AiRepository(ref.watch(apiClientProvider)),
);

/// The system share sheet; tests override it.
final shareServiceProvider = Provider<ShareService>((ref) => const ShareService());

/// Local reminders (document expiry); tests override it with a fake backend.
final notificationServiceProvider = Provider<NotificationService>((ref) => NotificationService());

/// On-device text recognition for expiry dates and receipts; tests override it.
final textRecognizerProvider = Provider<TextRecognizerService>(
  (ref) => const MlKitTextRecognizerService(),
);


/// Opens the camera and returns the path of the photo, or null when the user
/// backs out. Replaced in tests. Throws a PlatformException when camera
/// access is denied.
final cameraCaptureProvider = Provider<Future<String?> Function()>(
  (ref) => () async {
    final photo = await ImagePicker().pickImage(source: ImageSource.camera, imageQuality: 85);
    return photo?.path;
  },
);

final emergencyCardRepositoryProvider = Provider<EmergencyCardRepository>(
  (ref) => EmergencyCardRepository(ref.watch(localVaultProvider)),
);

final entryChecklistRepositoryProvider =
    Provider<EntryChecklistRepository>((ref) => EntryChecklistRepository());

/// Named people and who-owes-whom per trip, kept on the phone only.
final splitRepositoryProvider = Provider<SplitRepository>((ref) => SplitRepository());

/// "Before you leave" lists per trip, kept on the phone only.
final leaveChecklistRepositoryProvider =
    Provider<LeaveChecklistRepository>((ref) => LeaveChecklistRepository());

/// The destination time zone picked per trip, kept on the phone only.
final tripZoneRepositoryProvider = Provider<TripZoneRepository>((ref) => TripZoneRepository());

/// The lost-phone card: contact details, encrypted, on the phone only.
final lostPhoneCardRepositoryProvider = Provider<LostPhoneCardRepository>(
  (ref) => LostPhoneCardRepository(ref.watch(localVaultProvider)),
);
