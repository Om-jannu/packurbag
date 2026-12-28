import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../../models/expense.dart';
import '../api_client.dart';
/// The last rates that were fetched, kept on the phone for the offline cheat
/// sheet and the trip recap. [timestamp] is when the rates were published when
/// the server said so, otherwise when they were fetched.
class StoredRates {
  const StoredRates({required this.timestamp, required this.rates});
  final DateTime timestamp;
  final Map<String, double> rates;
}
/// SharedPreferences key for the last successful rates.
const storedRatesKey = 'currency_rates_v1';

/// Exchange rates and currency names for the Currency Converter screen and
/// cross-currency budget totals. Both calls go through the backend so the
/// Open Exchange Rates key never ships in client source — see
/// server/src/routes/currency.routes.ts.
class CurrencyRepository {
  CurrencyRepository(this._client);

  final ApiClient _client;

  static const _ratesCacheTtl = Duration(minutes: 15);
  // Currency names/codes practically never change — a much longer TTL than
  // rates is fine and saves a repeat fetch on every visit.
  static const _currencyNamesCacheTtl = Duration(hours: 24);

  Map<String, double>? _cachedRates;
  DateTime? _cachedRatesAt;
  Map<String, String>? _cachedCurrencyNames;
  DateTime? _cachedCurrencyNamesAt;

  /// USD-based rates: `1 USD == rates[code] code`. Empty when the response
  /// has no rates; an empty result isn't cached, so the next call retries.
  Future<Map<String, double>> fetchUsdBaseRates({bool forceRefresh = false}) async {
    final cached = _cachedRates;
    if (!forceRefresh && cached != null && _isFresh(_cachedRatesAt, _ratesCacheTtl)) {
      return cached;
    }
    final response = await _client.get('/currency/rates');
    final rates = response['rates'];
    if (rates is! Map) return {};
    final parsed = rates.map((code, value) => MapEntry(code as String, (value as num).toDouble()));
    if (parsed.isNotEmpty) {
      _cachedRates = parsed;
      _cachedRatesAt = DateTime.now();
      await _saveRates(parsed, response['timestamp']);
    }
    return parsed;
  }

  Future<void> _saveRates(Map<String, double> rates, Object? serverTimestamp) async {
    try {
      final at = serverTimestamp is num && serverTimestamp > 0
          ? DateTime.fromMillisecondsSinceEpoch(serverTimestamp.toInt() * 1000)
          : DateTime.now();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        storedRatesKey,
        jsonEncode({'timestamp': at.millisecondsSinceEpoch, 'rates': rates}),
      );
    } on Object {
      // The saved copy is a convenience; a failed save never fails a fetch.
    }
  }

  /// The rates saved by the last successful fetch, or null when there are
  /// none (or the saved copy is damaged). Needs no network.
  Future<StoredRates?> loadStoredRates() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(storedRatesKey);
      if (raw == null) return null;
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final rates = (decoded['rates'] as Map<String, dynamic>)
          .map((code, value) => MapEntry(code, (value as num).toDouble()));
      if (rates.isEmpty) return null;
      return StoredRates(
        timestamp: DateTime.fromMillisecondsSinceEpoch(decoded['timestamp'] as int),
        rates: rates,
      );
    } on Object {
      return null;
    }
  }

  /// Currency code → display name, e.g. `INR → Indian Rupee`.
  Future<Map<String, String>> fetchCurrencyNames({bool forceRefresh = false}) async {
    final cached = _cachedCurrencyNames;
    if (!forceRefresh &&
        cached != null &&
        _isFresh(_cachedCurrencyNamesAt, _currencyNamesCacheTtl)) {
      return cached;
    }
    final response = await _client.get('/currency/currencies');
    final names = response.map((code, name) => MapEntry(code, name.toString()));
    if (names.isNotEmpty) {
      _cachedCurrencyNames = names;
      _cachedCurrencyNamesAt = DateTime.now();
    }
    return names;
  }

  static bool _isFresh(DateTime? fetchedAt, Duration ttl) =>
      fetchedAt != null && DateTime.now().difference(fetchedAt) < ttl;

  /// Converts [amount] through USD. Null when either rate is missing, so
  /// callers can't mistake an unconverted amount for a converted one.
  double? convert({
    required double amount,
    required String from,
    required String to,
    required Map<String, double> usdBaseRates,
  }) {
    if (from == to) return amount;
    final fromRate = usdBaseRates[from];
    final toRate = usdBaseRates[to];
    if (fromRate == null || toRate == null) return null;
    final usdAmount = amount / fromRate;
    return usdAmount * toRate;
  }

  /// Sums [expenses] in [currency]. Expenses already in [currency] always count; the rest are converted, and any without a rate are left out and their currencies returned, so a total never silently mixes currencies.
  ({double total, Set<String> unconverted}) sumIn({
    required String currency,
    required Iterable<Expense> expenses,
    required Map<String, double> usdBaseRates,
  }) {
    var total = 0.0;
    final unconverted = <String>{};
    for (final expense in expenses) {
      final converted = convert(
        amount: expense.amount,
        from: expense.currency,
        to: currency,
        usdBaseRates: usdBaseRates,
      );
      if (converted == null) {
        unconverted.add(expense.currency);
      } else {
        total += converted;
      }
    }
    return (total: total, unconverted: unconverted);
  }
}
