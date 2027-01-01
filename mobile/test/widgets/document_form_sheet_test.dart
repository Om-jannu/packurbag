import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:packurbag/data/local_vault.dart';
import 'package:packurbag/data/repositories/documents_repository.dart';
import 'package:packurbag/models/travel_document.dart';
import 'package:packurbag/providers/repository_providers.dart';
import 'package:packurbag/services/notification_service.dart';
import 'package:packurbag/services/text_recognizer_service.dart';
import 'package:packurbag/theme/app_theme.dart';
import 'package:packurbag/widgets/document_form_sheet.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:timezone/timezone.dart' as tz;

import '../helpers/fake_api.dart';
import '../helpers/fake_path_provider.dart';

class _OnePhotoPicker extends ImagePickerPlatform with MockPlatformInterfaceMixin {
  @override
  Future<List<XFile>> getMultiImageWithOptions({
    MultiImagePickerOptions options = const MultiImagePickerOptions(),
  }) async =>
      [XFile.fromData(Uint8List.fromList(List.filled(8, 1)), path: '/picked/passport.jpg')];
}

class _FakeRecognizer implements TextRecognizerService {
  _FakeRecognizer(this.lines, {this.fails = false});
  final List<String> lines;
  final bool fails;
  final seen = <String>[];

  @override
  Future<List<String>> recognizeLines(String imagePath) async {
    seen.add(imagePath);
    if (fails) throw StateError('no');
    return lines;
  }
}

class _FakeBackend with NoCheckInBackend implements NotificationBackend {
  var enabled = false;
  var grant = true;
  var asked = 0;

  @override
  Future<void> initialize({required void Function(NotificationTap tap) onTap}) async {}
  @override
  Future<bool> requestPermission() async {
    asked++;
    enabled = grant;
    return grant;
  }

  @override
  Future<bool> areEnabled() async => enabled;
  @override
  Future<List<int>> pendingIds() async => [];
  @override
  Future<void> cancel(int id) async {}
  @override
  Future<void> schedule({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime when,
  }) async {}
}

/// Records what the form saves, without the encrypted storage.
class _RecordingRepo extends DocumentsRepository {
  _RecordingRepo() : super(LocalVault());
  final added = <TravelDocument>[];

  @override
  Future<TravelDocument> addDocument({
    required String userId,
    required String tripId,
    required String title,
    String notes = '',
    List<XFile> photos = const [],
    DateTime? expiryDate,
    int? reminderLeadDays,
  }) async {
    final doc = TravelDocument(
      id: 'new',
      tripId: tripId,
      title: title,
      notes: notes,
      expiryDate: expiryDate,
      reminderLeadDays: reminderLeadDays,
    );
    added.add(doc);
    return doc;
  }

  @override
  Future<List<TravelDocument>> fetchAllDocuments({required String userId}) async => added;

  @override
  Future<List<TravelDocument>> fetchDocuments({required String userId, required String tripId}) async =>
      added;
}

void main() {
  late FakePathProvider paths;
  late _RecordingRepo repo;
  late _FakeBackend backend;

  setUp(() {
    setUpStorage();
    paths = installFakePathProvider();
    LocalVault.resetForTest();
    repo = _RecordingRepo();
    backend = _FakeBackend();
    ImagePickerPlatform.instance = _OnePhotoPicker();
  });
  tearDown(() => paths.dispose());

  Future<void> open(WidgetTester tester, {_FakeRecognizer? recognizer}) async {
    tester.view.physicalSize = const Size(800, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          documentsRepositoryProvider.overrideWithValue(repo),
          notificationServiceProvider.overrideWithValue(
            NotificationService(backend: backend, localTimeZone: () async => 'UTC', supported: true),
          ),
          textRecognizerProvider.overrideWithValue(recognizer ?? _FakeRecognizer(const [])),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showDocumentFormSheet(context, userId: 'u1', tripId: 't1'),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  Future<void> pickExpiryDate(WidgetTester tester) async {
    await tester.tap(find.text('Not set'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
  }

  Future<void> addPhoto(WidgetTester tester) async {
    await tester.tap(find.byIcon(LucideIcons.plus));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose from gallery'));
    await tester.pumpAndSettle();
  }

  testWidgets('the expiry date is optional and the entry saves without it', (tester) async {
    await open(tester);
    expect(find.text('Not set'), findsOneWidget);
    expect(find.text('Remind me'), findsNothing);
    await tester.enterText(find.byType(TextFormField).first, 'Day one');
    await tester.tap(find.text('Save entry'));
    await tester.pumpAndSettle();
    final saved = repo.added;
    expect(saved.single.title, 'Day One');
    expect(saved.single.expiryDate, isNull);
    expect(saved.single.reminderLeadDays, isNull);
  });

  testWidgets('a picked date saves with the default 30-day reminder', (tester) async {
    backend.enabled = true;
    await open(tester);
    await tester.enterText(find.byType(TextFormField).first, 'Passport');
    await pickExpiryDate(tester);
    await tester.tap(find.text('Save entry'));
    await tester.pumpAndSettle();
    expect(repo.added.single.expiryDate, isNotNull);
    expect(repo.added.single.reminderLeadDays, 30);
  });

  testWidgets('a date from the picker shows a reminder that defaults to 30 days', (tester) async {
    await open(tester);
    await pickExpiryDate(tester);
    expect(find.text('Not set'), findsNothing);
    expect(find.text('Remind me'), findsOneWidget);
    expect(find.text('30 days before'), findsOneWidget);
    // Asking for the notification permission happens now, not at launch.
    expect(backend.asked, 1);
  });

  testWidgets('a refused notification permission shows an inline note', (tester) async {
    backend.grant = false;
    await open(tester);
    await pickExpiryDate(tester);
    expect(find.textContaining('Notifications are off'), findsOneWidget);
  });

  testWidgets('clearing the date hides the reminder choice again', (tester) async {
    await open(tester);
    await pickExpiryDate(tester);
    await tester.tap(find.byTooltip('Clear expiry date'));
    await tester.pumpAndSettle();
    expect(find.text('Not set'), findsOneWidget);
    expect(find.text('Remind me'), findsNothing);
  });

  testWidgets('a photo with a readable date offers chips; tapping one fills the field',
      (tester) async {
    final recognizer = _FakeRecognizer(['PASSPORT', 'Date of expiry', '12 MAR 2031']);
    await open(tester, recognizer: recognizer);
    await addPhoto(tester);
    expect(recognizer.seen, ['/picked/passport.jpg']);
    expect(find.text('Use 12 Mar 2031'), findsOneWidget);
    expect(find.text('Read on your phone. Nothing is uploaded.'), findsOneWidget);
    expect(find.text('Not set'), findsOneWidget, reason: 'never filled in without a tap');
    await tester.tap(find.text('Use 12 Mar 2031'));
    await tester.pumpAndSettle();
    expect(find.text('12 Mar 2031'), findsOneWidget);
    expect(find.text('Use 12 Mar 2031'), findsNothing);
  });

  testWidgets('no date in the photo shows nothing, and a recognizer failure is silent',
      (tester) async {
    await open(tester, recognizer: _FakeRecognizer(['just words']));
    await addPhoto(tester);
    expect(find.textContaining('Use '), findsNothing);
    expect(find.text('Read on your phone. Nothing is uploaded.'), findsNothing);
  });

  testWidgets('a failing recognizer leaves the form untouched', (tester) async {
    await open(tester, recognizer: _FakeRecognizer(const [], fails: true));
    await addPhoto(tester);
    expect(find.textContaining('Use '), findsNothing);
    expect(find.text('Not set'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a failing recognizer says so and the form stays usable', (tester) async {
    await open(tester, recognizer: _FakeRecognizer(const [], fails: true));
    await addPhoto(tester);
    expect(find.text("Couldn't read the text from this photo."), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, 'Passport');
    await tester.tap(find.text('Save entry'));
    await tester.pumpAndSettle();
    expect(repo.added.single.title, 'Passport');
  });
}
