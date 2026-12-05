import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'repository_providers.dart';
/// USD-based exchange rates, shared by the Trips list cards and the trip
/// Budget tab so they convert expenses with the same rates.
final usdRatesProvider = FutureProvider<Map<String, double>>((ref) {
  return ref.watch(currencyRepositoryProvider).fetchUsdBaseRates();
});
