import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:packurbag/data/local_vault.dart';
import 'package:packurbag/data/repositories/documents_repository.dart';
import 'package:packurbag/data/vault_backup.dart';
import 'package:packurbag/models/travel_document.dart';
import 'package:packurbag/models/trip.dart';
import 'package:packurbag/models/user.dart';
import 'package:packurbag/providers/auth_provider.dart';
import 'package:packurbag/providers/repository_providers.dart';
import 'package:packurbag/providers/trip_providers.dart';
import 'package:packurbag/screens/vault_backup_screen.dart';
import 'package:packurbag/services/notification_service.dart';
import 'package:packurbag/theme/app_theme.dart';
import 'package:packurbag/utils/share_service.dart';

import '../helpers/fake_api.dart';

class _FakeAuth extends AuthNotifier {
  @override
  Future<User?> build() async => const User(id: 'u1', username: 'asha', userEmail: 'a@b.c');
}

class _FakeTrips extends TripsNotifier {
  _FakeTrips(super.userId);
  @override
  Future<List<Trip>> build() async => [
        Trip(
          id: 't1',
          title: 'Goa',
          destination: 'Goa',
          startDate: DateTime.utc(2026, 12),
          endDate: DateTime.utc(2026, 12, 5),
        ),
      ];
}

class _FakeShare extends ShareService {
  final shared = <({String name, Uint8List bytes, String mime})>[];
  @override
  Future<void> shareBytes({
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
  }) async =>
      shared.add((name: fileName, bytes: bytes, mime: mimeType));
}

class _FakeRepo extends DocumentsRepository {
  _FakeRepo() : super(LocalVault());
  List<BackupDocument> toExport = const [];
  List<TravelDocument> here = const [];
  ({List<BackupDocument> documents, String? fallback, Set<String> tripIds})? imported;

  @override
  Future<({List<BackupDocument> documents, int skipped})> readAllForBackup({
    required String userId,
  }) async =>
      (documents: toExport, skipped: 0);

  @override
  Future<List<TravelDocument>> fetchAllDocuments({required String userId}) async => here;

  @override
  Future<RestoreResult> importFromBackup({
    required String userId,
    required List<BackupDocument> documents,
    required Set<String> existingTripIds,
    String? fallbackTripId,
  }) async {
    imported = (documents: documents, fallback: fallbackTripId, tripIds: existingTripIds);
    return RestoreResult(imported: documents.length - 1, alreadyHere: 1, skippedNoTrip: 0);
  }
}

class _NoNotifications with NoCheckInBackend implements NotificationBackend {
  @override
  Future<void> initialize({required void Function(NotificationTap tap) onTap}) async {}
  @override
  Future<bool> requestPermission() async => true;
  @override
  Future<bool> areEnabled() async => true;
  @override
  Future<List<int>> pendingIds() async => [];
  @override
  Future<void> cancel(int id) async {}
  @override
  Future<void> schedule({required int id, required String title, required String body, required when}) async {}
}

void main() {
  late _FakeShare share;
  late _FakeRepo repo;
  Uint8List? pickedFile;
  final saved = <({String name, Uint8List bytes})>[];
  var saveCancelled = false;
  Object? saveError;

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 10));
    }
  }

  Future<void> open(WidgetTester tester) async {
    setUpStorage();
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    share = _FakeShare();
    repo = _FakeRepo();
    saved.clear();
    saveCancelled = false;
    saveError = null;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(_FakeAuth.new),
          tripsProvider('u1').overrideWith(() => _FakeTrips('u1')),
          shareServiceProvider.overrideWithValue(share),
          documentsRepositoryProvider.overrideWithValue(repo),
          notificationServiceProvider.overrideWithValue(
            NotificationService(backend: _NoNotifications(), supported: false),
          ),
          backupIterationsProvider.overrideWithValue(1000),
          backupMinIterationsProvider.overrideWithValue(1000),
          backupFileSaverProvider.overrideWithValue((name, bytes) async {
            if (saveError != null) throw saveError!;
            if (saveCancelled) return false;
            saved.add((name: name, bytes: bytes));
            return true;
          }),
          backupFilePickerProvider.overrideWithValue(() async => pickedFile),
        ],
        child: MaterialApp(theme: AppTheme.light(), home: const VaultBackupScreen()),
      ),
    );
    await settle(tester);
  }

  testWidgets('export needs matching passwords of at least 8 characters', (tester) async {
    await open(tester);
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'short');
    await tester.tap(find.text('Create and share backup'));
    await tester.pump();
    expect(find.text('Use at least 8 characters'), findsOneWidget);
    await tester.enterText(fields.at(0), 'long enough pw');
    await tester.enterText(fields.at(1), 'different pw');
    await tester.tap(find.text('Create and share backup'));
    await tester.pump();
    expect(find.text('Passwords do not match'), findsOneWidget);
    expect(share.shared, isEmpty);
    expect(find.textContaining('cannot be opened'), findsOneWidget);
  });

  testWidgets('export shares an encrypted .pkbvault file that opens with the password',
      (tester) async {
    await open(tester);
    repo.toExport = [const BackupDocument(id: 'd1', tripId: 't1', title: 'Passport')];
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'long enough pw');
    await tester.enterText(fields.at(1), 'long enough pw');
    await tester.tap(find.text('Create and share backup'));
    await settle(tester);
    final file = share.shared.single;
    expect(file.name, matches(RegExp(r'^packurbag-vault-\d{4}-\d{2}-\d{2}\.pkbvault$')));
    final decoded = await tester.runAsync(
      () => decodeBackup(file.bytes, 'long enough pw', minIterations: 1000),
    );
    expect(decoded!.documents.single.title, 'Passport');
    expect(find.textContaining('Backup created with 1 document'), findsOneWidget);
    // The password fields are cleared afterwards.
    expect(tester.widget<TextFormField>(fields.at(0)).controller!.text, isEmpty);
  });

  Future<void> fillExport(WidgetTester tester) async {
    repo.toExport = [const BackupDocument(id: 'd1', tripId: 't1', title: 'Passport')];
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'long enough pw');
    await tester.enterText(fields.at(1), 'long enough pw');
  }

  testWidgets('save to this phone writes only the encrypted bytes', (tester) async {
    await open(tester);
    await fillExport(tester);
    await tester.tap(find.text('Save to this phone'));
    await settle(tester);
    final file = saved.single;
    expect(file.name, matches(RegExp(r'^packurbag-vault-\d{4}-\d{2}-\d{2}\.pkbvault$')));
    expect(share.shared, isEmpty);
    expect(String.fromCharCodes(file.bytes), isNot(contains('Passport')));
    final decoded = await tester.runAsync(
      () => decodeBackup(file.bytes, 'long enough pw', minIterations: 1000),
    );
    expect(decoded!.documents.single.title, 'Passport');
    expect(find.textContaining('Backup saved with 1 document'), findsOneWidget);
  });

  testWidgets('closing the save dialog shows no error and keeps the form', (tester) async {
    await open(tester);
    await fillExport(tester);
    saveCancelled = true;
    await tester.tap(find.text('Save to this phone'));
    await settle(tester);
    expect(saved, isEmpty);
    expect(find.textContaining('Backup saved'), findsNothing);
    expect(find.textContaining("Couldn't"), findsNothing);
    expect(tester.widget<TextFormField>(find.byType(TextFormField).at(0)).controller!.text,
        'long enough pw');
  });

  testWidgets('a failed save shows the generic error', (tester) async {
    await open(tester);
    await fillExport(tester);
    saveError = StateError('disk full');
    await tester.tap(find.text('Save to this phone'));
    await settle(tester);
    expect(find.text("Couldn't create the backup. Please try again."), findsOneWidget);
  });

  testWidgets('restore previews counts, then imports without overwriting', (tester) async {
    pickedFile = await tester.runAsync(() => encodeBackup(
          const [
            BackupDocument(id: 'mine', tripId: 't1', title: 'Already here'),
            BackupDocument(id: 'new', tripId: 'other-trip', title: 'Orphan'),
          ],
          'restore pw 1',
          iterations: 1000,
        ));
    await open(tester);
    repo.here = const [TravelDocument(id: 'mine', tripId: 't1', title: 'Mine')];
    await tester.tap(find.text('Choose backup file'));
    await settle(tester);
    await tester.enterText(find.byType(TextFormField).last, 'restore pw 1');
    await tester.tap(find.text('Open backup'));
    await settle(tester);
    expect(
      find.text('2 documents, 1 already on this phone, 1 for trips not on this account'),
      findsOneWidget,
    );
    await tester.tap(find.byType(DropdownButtonFormField<String?>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Goa').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Import'));
    await settle(tester);
    expect(repo.imported!.fallback, 't1');
    expect(repo.imported!.tripIds, {'t1'});
    expect(find.textContaining('Restored 1 document.'), findsOneWidget);
  });

  testWidgets('a wrong password says so and imports nothing', (tester) async {
    pickedFile = await tester.runAsync(() => encodeBackup(
          const [BackupDocument(id: 'a', tripId: 't1', title: 'A')],
          'restore pw 1',
          iterations: 1000,
        ));
    await open(tester);
    await tester.tap(find.text('Choose backup file'));
    await settle(tester);
    await tester.enterText(find.byType(TextFormField).last, 'nope nope');
    await tester.tap(find.text('Open backup'));
    await settle(tester);
    expect(find.text(BackupException.wrongPasswordOrDamaged), findsOneWidget);
    expect(find.text('Import'), findsNothing);
    expect(repo.imported, isNull);
  });

  test('password strength hint', () {
    expect(passwordStrength('abc'), 'Too short');
    expect(passwordStrength('abcdefgh'), 'Weak');
    expect(passwordStrength('abcdefgh12'), 'Fair');
    expect(passwordStrength('Abcdefgh12!x'), 'Strong');
    expect(passwordStrength('correct horse battery'), 'Strong');
  });
}
