import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:packurbag/data/api_client.dart';
import 'package:packurbag/data/local_vault.dart';
import 'package:packurbag/data/repositories/expense_receipts_repository.dart';
import 'package:packurbag/data/repositories/trips_cache_repository.dart';
import 'package:packurbag/models/trip.dart';
import 'package:packurbag/models/user.dart';
import 'package:packurbag/providers/auth_provider.dart';
import 'package:packurbag/providers/repository_providers.dart';
import 'package:packurbag/providers/trip_providers.dart';
import 'package:packurbag/screens/upi_screenshot_screen.dart';
import 'package:packurbag/services/notification_service.dart';
import 'package:packurbag/services/share_intake_service.dart';
import 'package:packurbag/services/text_recognizer_service.dart';
import 'package:packurbag/theme/app_theme.dart';

import '../helpers/fake_api.dart';

const _path = '/data/user/0/com.packurbag.app/cache/shared_in/share-1.img';

class _SignedIn extends AuthNotifier {
  @override
  Future<User?> build() async => const User(id: 'u1', username: 'asha', userEmail: 'a@b.c');
}

class _SignedOut extends AuthNotifier {
  @override
  Future<User?> build() async => null;
}

class _Trips extends TripsNotifier {
  _Trips(this.list) : super('u1');
  final List<Trip> list;
  @override
  Future<List<Trip>> build() async => list;
}

class _NoCache extends TripsCacheRepository {
  @override
  Future<void> write(String userId, List<Trip> trips, {DateTime? now}) async {}
}

class _RecordingReceipts extends ExpenseReceiptsRepository {
  _RecordingReceipts({this.fails = false}) : super(LocalVault());
  final bool fails;
  final saved = <List<XFile>>[];
  @override
  Future<List<String>> fetchReceiptPhotos({required String userId, required String expenseId}) async =>
      const [];
  @override
  Future<void> saveReceiptPhotos({
    required String userId,
    required String expenseId,
    required List<String> existingPhotoPaths,
    List<XFile> newPhotos = const [],
  }) async {
    if (fails) throw StateError('disk full');
    saved.add(newPhotos);
  }
}

class _Recognizer implements TextRecognizerService {
  _Recognizer(this.lines, {this.fails = false});
  final List<String> lines;
  final bool fails;
  @override
  Future<List<String>> recognizeLines(String imagePath) async {
    if (fails) throw StateError('no');
    return lines;
  }
}

Trip _trip(String id, String title, DateTime start, DateTime end) =>
    Trip(id: id, title: title, destination: 'X', startDate: start, endDate: end);

const _gpay = [
  'Completed',
  '₹1,250',
  'Paid to',
  'ASHA KUMAR',
  'asha.kumar@okaxis',
  '11 Nov 2026, 8:32 AM',
  'UPI transaction ID',
  '412345678901',
];

void main() {
  late FakeAdapter adapter;
  late _RecordingReceipts receipts;
  late List<String> deleted;

  final now = DateTime.now();
  final current = _trip(
    'current',
    'Goa now',
    now.subtract(const Duration(days: 1)),
    now.add(const Duration(days: 3)),
  );
  final later = _trip('later', 'Japan later', now.add(const Duration(days: 60)), now.add(const Duration(days: 66)));

  Future<void> open(
    WidgetTester tester, {
    List<String> lines = _gpay,
    bool recognizerFails = false,
    List<Trip>? trips,
    bool signedIn = true,
    String path = _path,
    bool receiptsFail = false,
  }) async {
    setUpStorage(secure: storedTokens());
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    deleted = [];
    receipts = _RecordingReceipts(fails: receiptsFail);
    adapter = FakeAdapter((o) async => json(200, {
          'success': true,
          'data': {
            '_id': 'e9',
            'title': 'x',
            'amount': 1,
            'date': '2026-11-11T12:00:00.000Z',
          },
        }));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(signedIn ? _SignedIn.new : _SignedOut.new),
          tripsProvider('u1').overrideWith(() => _Trips(trips ?? [later, current])),
          tripsCacheRepositoryProvider.overrideWithValue(_NoCache()),
          apiClientProvider.overrideWithValue(ApiClient.forTesting(adapter: adapter)),
          expenseReceiptsRepositoryProvider.overrideWithValue(receipts),
          textRecognizerProvider.overrideWithValue(_Recognizer(lines, fails: recognizerFails)),
          sharedImageDeleterProvider.overrideWithValue((p) async => deleted.add(p)),
          notificationServiceProvider.overrideWithValue(NotificationService(supported: false)),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => UpiScreenshotScreen(imagePath: path)),
                ),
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

  String fieldText(WidgetTester tester, int index) =>
      tester.widget<TextFormField>(find.byType(TextFormField).at(index)).controller!.text;

  testWidgets('parsed values fill the form and the current trip is picked', (tester) async {
    await open(tester);
    expect(fieldText(tester, 0), 'ASHA KUMAR');
    expect(fieldText(tester, 1), '1250');
    expect(fieldText(tester, 2), 'INR');
    expect(find.text('11 Nov 2026'), findsOneWidget);
    expect(find.text('Goa now'), findsOneWidget);
    expect(find.byKey(const Key('statusWarning')), findsNothing);
  });

  testWidgets('the next upcoming trip is the default when none includes today', (tester) async {
    final past = _trip('past', 'Old trip', now.subtract(const Duration(days: 90)), now.subtract(const Duration(days: 80)));
    await open(tester, trips: [past, later]);
    expect(find.text('Japan later'), findsOneWidget);
  });

  test('defaultTripId order', () {
    final past = _trip('past', 'Old', now.subtract(const Duration(days: 90)), now.subtract(const Duration(days: 80)));
    expect(UpiScreenshotScreenTestHooks.defaultTripId([past, later, current], now), 'current');
    expect(UpiScreenshotScreenTestHooks.defaultTripId([past, later], now), 'later');
    expect(UpiScreenshotScreenTestHooks.defaultTripId([past], now), 'past');
    expect(UpiScreenshotScreenTestHooks.defaultTripId([], now), isNull);
  });

  testWidgets('no trips shows the create-a-trip state', (tester) async {
    await open(tester, trips: const []);
    expect(find.text('Create a trip first'), findsOneWidget);
    expect(find.text('Create trip'), findsOneWidget);
    expect(find.byKey(const Key('saveExpense')), findsNothing);
  });

  testWidgets('signed out shows a sign-in message and no form', (tester) async {
    await open(tester, signedIn: false);
    expect(find.text('Sign in first'), findsOneWidget);
    expect(find.byKey(const Key('saveExpense')), findsNothing);
  });

  testWidgets('a bad path shows nothing to read', (tester) async {
    await open(tester, path: '/etc/passwd');
    expect(find.text('No screenshot to read'), findsOneWidget);
  });

  testWidgets('saving posts the confirmed values, attaches the screenshot and deletes the cache copy',
      (tester) async {
    await open(tester);
    await tester.enterText(find.byType(TextFormField).at(1), '1300');
    await tester.ensureVisible(find.byKey(const Key('saveExpense')));
    await tester.tap(find.byKey(const Key('saveExpense')));
    await tester.pumpAndSettle();
    final post = adapter.to('/trips/current/expenses').single;
    final body = post.data as Map;
    expect(body['title'], 'ASHA KUMAR');
    expect(body['amount'], 1300.0);
    expect(body['currency'], 'INR');
    expect(body['category'], 'Other');
    expect(body['date'], startsWith('2026-11-11'));
    expect(receipts.saved.single.single.path, _path);
    // The screen closed, and the cache copy is gone.
    expect(find.byType(UpiScreenshotScreen), findsNothing);
    expect(deleted, contains(_path));
  });

  testWidgets('nothing is saved until the user confirms', (tester) async {
    await open(tester);
    expect(adapter.to('/trips/current/expenses'), isEmpty);
    expect(receipts.saved, isEmpty);
  });

  testWidgets('the reference is shown but never saved unless the switch is on', (tester) async {
    await open(tester);
    expect(find.byKey(const Key('referenceText')), findsOneWidget);
    expect(find.textContaining('412345678901'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('saveExpense')));
    await tester.tap(find.byKey(const Key('saveExpense')));
    await tester.pumpAndSettle();
    final body = adapter.to('/trips/current/expenses').single.data as Map;
    expect(body.values.join(' '), isNot(contains('412345678901')));
    expect(body.values.join(' '), isNot(contains('okaxis')));
  });

  testWidgets('with the switch on the reference goes into the title only', (tester) async {
    await open(tester);
    await tester.ensureVisible(find.byKey(const Key('referenceSwitch')));
    await tester.tap(find.byKey(const Key('referenceSwitch')));
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('saveExpense')));
    await tester.tap(find.byKey(const Key('saveExpense')));
    await tester.pumpAndSettle();
    final body = adapter.to('/trips/current/expenses').single.data as Map;
    expect(body['title'], 'ASHA KUMAR · ref 412345678901');
  });

  testWidgets('the UPI id and phone are suggestions only, and the phone is masked', (tester) async {
    await open(tester, lines: const ['Payment successful', '₹10', 'Paid to', '+91 98765 43210', 'shop@ybl']);
    expect(fieldText(tester, 0), 'UPI payment');
    expect(find.text('shop@ybl'), findsOneWidget);
    expect(find.text('••••3210'), findsOneWidget);
    expect(find.textContaining('98765'), findsNothing);
    await tester.tap(find.byKey(const Key('upiIdChip')));
    await tester.pump();
    expect(fieldText(tester, 0), 'shop@ybl');
    await tester.tap(find.byKey(const Key('phoneChip')));
    await tester.pump();
    expect(fieldText(tester, 0), 'UPI to ••••3210');
  });

  testWidgets('a recognizer failure leaves a usable form', (tester) async {
    await open(tester, recognizerFails: true);
    expect(find.textContaining("Couldn't read this screenshot"), findsOneWidget);
    expect(fieldText(tester, 0), isEmpty);
    await tester.enterText(find.byType(TextFormField).at(0), 'Chai');
    await tester.enterText(find.byType(TextFormField).at(1), '20');
    await tester.ensureVisible(find.byKey(const Key('saveExpense')));
    await tester.tap(find.byKey(const Key('saveExpense')));
    await tester.pumpAndSettle();
    final body = adapter.to('/trips/current/expenses').single.data as Map;
    expect(body['title'], 'Chai');
    expect(body['amount'], 20.0);
  });

  testWidgets('text that is not a payment says so and leaves the form empty', (tester) async {
    await open(tester, lines: const ['Beach Shack Menu', 'Open 9 to 5']);
    expect(find.textContaining("doesn't look like a payment"), findsOneWidget);
  });

  testWidgets('a failed payment shows a warning that does not block saving', (tester) async {
    await open(tester, lines: const ['Payment failed', '₹500', 'Paid to', 'Shop']);
    expect(find.byKey(const Key('statusWarning')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('saveExpense')));
    await tester.tap(find.byKey(const Key('saveExpense')));
    await tester.pumpAndSettle();
    expect(adapter.to('/trips/current/expenses'), hasLength(1));
  });

  testWidgets('an invalid amount is not posted', (tester) async {
    await open(tester, lines: const ['Beach Shack Menu']);
    await tester.enterText(find.byType(TextFormField).at(0), 'Chai');
    await tester.ensureVisible(find.byKey(const Key('saveExpense')));
    await tester.tap(find.byKey(const Key('saveExpense')));
    await tester.pumpAndSettle();
    expect(adapter.to('/trips/current/expenses'), isEmpty);
    expect(find.text('Enter a valid amount'), findsOneWidget);
  });

  testWidgets('a receipt attach failure is reported but the expense is kept', (tester) async {
    await open(tester, receiptsFail: true);
    await tester.ensureVisible(find.byKey(const Key('saveExpense')));
    await tester.tap(find.byKey(const Key('saveExpense')));
    await tester.pumpAndSettle();
    expect(adapter.to('/trips/current/expenses'), hasLength(1));
    expect(find.text('Expense saved, but attaching the screenshot failed.'), findsOneWidget);
  });
}
