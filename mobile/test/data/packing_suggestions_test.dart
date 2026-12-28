import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/packing_suggestions.dart';
import 'package:packurbag/data/repositories/weather_repository.dart';

final today = DateTime.utc(2026, 6, 1);

ForecastDay day(int d, {double min = 18, double max = 25, double rain = 0, String condition = 'Clear'}) =>
    ForecastDay(date: DateTime.utc(2026, 6, d), minC: min, maxC: max, rainChance: rain, condition: condition);

Weather now({double temp = 20, double feels = 20, String condition = 'Clear'}) => Weather(
      tempCelsius: temp,
      feelsLikeCelsius: feels,
      condition: condition,
      description: '',
      icon: '',
      cityName: 'Goa',
    );

PackingSuggestions run({
  int start = 2,
  int end = 4,
  List<ForecastDay>? forecast,
  Weather? current,
  Set<String> existing = const {},
}) =>
    suggestPacking(
      tripStart: DateTime.utc(2026, 6, start),
      tripEnd: DateTime.utc(2026, 6, end),
      forecast: forecast ?? [for (var d = 1; d <= 5; d++) day(d)],
      current: current,
      today: today,
      existingTexts: existing,
    );

List<String> texts(PackingSuggestions s) => [for (final i in s.items) i.text];

void main() {
  test('mild dry weather suggests nothing', () {
    final s = run();
    expect(s.items, isEmpty);
    expect(s.usedForecast, isTrue);
    expect(s.basedOnCurrentWeather, isFalse);
  });

  test('rain chance of 40% or more suggests an umbrella and a rain jacket', () {
    final s = run(forecast: [day(2), day(3, rain: 0.4)]);
    expect(texts(s), ['Umbrella', 'Rain jacket']);
    expect(s.items.first.reason, 'Rain likely on 3 Jun');
    expect(s.items.first.category, 'Accessories');
  });

  test('a rain condition counts even with a low chance', () {
    expect(texts(run(forecast: [day(2, condition: 'Drizzle', rain: 0.1)])), contains('Umbrella'));
    expect(texts(run(forecast: [day(2, condition: 'Thunderstorm')])), contains('Rain jacket'));
    expect(texts(run(forecast: [day(2, rain: 0.39)])), isEmpty);
  });

  test('rain outside the trip days is ignored', () {
    expect(run(start: 2, end: 3, forecast: [day(2), day(3), day(5, rain: 0.9)]).items, isEmpty);
  });

  test('cold: under 10°C a warm jacket and gloves; under 2°C thermal layers too', () {
    expect(texts(run(forecast: [day(2, min: 9.5)])), ['Warm jacket', 'Gloves']);
    expect(texts(run(forecast: [day(2, min: 1)])), ['Warm jacket', 'Gloves', 'Thermal layers']);
    expect(run(forecast: [day(2, min: 4)]).items.first.reason, 'Lows of 4°C on 2 Jun');
  });

  test('heat: 30°C brings sun items; 35°C adds light cotton clothes', () {
    expect(texts(run(forecast: [day(2, max: 30)])), ['Sunscreen', 'Hat', 'Water bottle']);
    expect(texts(run(forecast: [day(2, max: 36)])),
        ['Sunscreen', 'Hat', 'Water bottle', 'Light cotton clothes']);
    expect(texts(run(forecast: [day(2, max: 29.9)])), isEmpty);
  });

  test('snow suggests waterproof boots', () {
    expect(texts(run(forecast: [day(2, min: 5, condition: 'Snow')])), contains('Waterproof boots'));
  });

  test('items already on the list are left out, ignoring case and spaces', () {
    final s = run(forecast: [day(2, rain: 0.8)], existing: {'  umbrella '});
    expect(texts(s), ['Rain jacket']);
  });

  test('a trip beyond the forecast uses current weather and says so', () {
    final s = run(start: 20, end: 25, current: now(condition: 'Rain', temp: 8, feels: 6));
    expect(s.basedOnCurrentWeather, isTrue);
    expect(s.usedForecast, isFalse);
    expect(texts(s), containsAll(['Umbrella', 'Rain jacket', 'Warm jacket', 'Gloves']));
    expect(s.items.first.reason, 'Rain likely now');
  });

  test('a trip partly in the forecast uses both and flags current weather', () {
    final s = run(start: 4, end: 9, forecast: [day(4, max: 31), day(5)], current: now(condition: 'Snow', temp: 0));
    expect(s.usedForecast, isTrue);
    expect(s.basedOnCurrentWeather, isTrue);
    expect(texts(s), containsAll(['Sunscreen', 'Waterproof boots', 'Thermal layers']));
  });

  test('beyond the forecast without current weather gives nothing', () {
    final s = run(start: 20, end: 25);
    expect(s.items, isEmpty);
    expect(s.basedOnCurrentWeather, isFalse);
  });

  test('a trip that has already ended gives nothing', () {
    final s = suggestPacking(
      tripStart: DateTime.utc(2026, 5, 1),
      tripEnd: DateTime.utc(2026, 5, 3),
      forecast: [day(1, rain: 1)],
      current: now(condition: 'Rain'),
      today: today,
      existingTexts: const {},
    );
    expect(s.items, isEmpty);
  });

  test('a trip under way only looks at today onwards', () {
    final s = suggestPacking(
      tripStart: DateTime.utc(2026, 5, 28),
      tripEnd: DateTime.utc(2026, 6, 2),
      forecast: [day(1), day(2, rain: 0.9)],
      today: today,
      existingTexts: const {},
    );
    expect(texts(s), ['Umbrella', 'Rain jacket']);
    expect(s.basedOnCurrentWeather, isFalse);
  });
}
