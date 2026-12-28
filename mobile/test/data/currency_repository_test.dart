import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/api_client.dart';
import 'package:packurbag/data/repositories/currency_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../helpers/fake_api.dart';

void main() {
  late FakeAdapter adapter;
  late CurrencyRepository repo;

  setUp(() {
    setUpStorage(secure: storedTokens());
    adapter = FakeAdapter((o) async => json(200, {
          'timestamp': 1800000000,
          'rates': {'USD': 1, 'INR': 80.5, 'EUR': 0.9},
        }));
    repo = CurrencyRepository(ApiClient.forTesting(adapter: adapter));
  });

  test('nothing is stored before a fetch', () async {
    expect(await repo.loadStoredRates(), isNull);
  });

  test('a successful fetch saves the rates with the server timestamp', () async {
    final live = await repo.fetchUsdBaseRates();
    expect(live['INR'], 80.5);
    final stored = (await CurrencyRepository(ApiClient.forTesting(adapter: FakeAdapter(unreachable)))
        .loadStoredRates())!;
    expect(stored.rates, {'USD': 1.0, 'INR': 80.5, 'EUR': 0.9});
    expect(stored.timestamp.millisecondsSinceEpoch, 1800000000 * 1000);
  });

  test('the saved rates load while offline', () async {
    await repo.fetchUsdBaseRates();
    adapter.handler = unreachable;
    await expectLater(repo.fetchUsdBaseRates(forceRefresh: true), throwsA(anything));
    final stored = await repo.loadStoredRates();
    expect(stored, isNotNull);
    expect(stored!.rates['EUR'], 0.9);
  });

  test('without a numeric server timestamp the fetch time is used', () async {
    adapter.handler = (o) async => json(200, {
          'timestamp': 'later',
          'rates': {'USD': 1, 'INR': 80},
        });
    final before = DateTime.now().subtract(const Duration(seconds: 1));
    await repo.fetchUsdBaseRates();
    final stored = (await repo.loadStoredRates())!;
    expect(stored.timestamp.isAfter(before), isTrue);
    expect(stored.timestamp.isAfter(DateTime.now().add(const Duration(seconds: 1))), isFalse);
  });

  test('an empty answer saves nothing and keeps the earlier rates', () async {
    await repo.fetchUsdBaseRates();
    adapter.handler = (o) async => json(200, {'rates': {}});
    await repo.fetchUsdBaseRates(forceRefresh: true);
    expect((await repo.loadStoredRates())!.rates['INR'], 80.5);
  });

  test('damaged saved data reads as none', () async {
    SharedPreferences.setMockInitialValues({storedRatesKey: 'not json'});
    expect(await repo.loadStoredRates(), isNull);
  });
}
