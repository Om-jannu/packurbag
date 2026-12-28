import '../app_exception.dart';
import '../api_client.dart';

class Weather {
  const Weather({
    required this.tempCelsius,
    required this.feelsLikeCelsius,
    required this.condition,
    required this.description,
    required this.icon,
    required this.cityName,
  });

  final double tempCelsius;
  final double feelsLikeCelsius;
  final String condition;
  final String description;
  final String icon;
  final String cityName;

  factory Weather.fromJson(Map<String, dynamic> json) {
    return Weather(
      tempCelsius: (json['tempCelsius'] as num?)?.toDouble() ?? 0,
      feelsLikeCelsius: (json['feelsLikeCelsius'] as num?)?.toDouble() ?? 0,
      condition: json['condition'] as String? ?? '',
      description: json['description'] as String? ?? '',
      icon: json['icon'] as String? ?? '',
      cityName: json['cityName'] as String? ?? '',
    );
  }
}

/// One day of the 5-day forecast, summarised by the server
/// (weather.routes.ts, GET /weather/forecast). [date] is that calendar day in
/// the destination, as UTC midnight.
class ForecastDay {
  const ForecastDay({
    required this.date,
    required this.minC,
    required this.maxC,
    this.rainChance = 0,
    this.rainMm = 0,
    this.condition = '',
  });

  final DateTime date;
  final double minC;
  final double maxC;

  /// 0..1, the highest chance of rain in any 3-hour step that day.
  final double rainChance;
  final double rainMm;

  /// OpenWeatherMap's main condition ("Rain", "Snow", "Clear", ...).
  final String condition;

  static ForecastDay? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final date = DateTime.tryParse(raw['date'] as String? ?? '');
    final min = raw['minC'];
    final max = raw['maxC'];
    if (date == null || min is! num || max is! num) return null;
    return ForecastDay(
      date: DateTime.utc(date.year, date.month, date.day),
      minC: min.toDouble(),
      maxC: max.toDouble(),
      rainChance: (raw['rainChance'] as num?)?.toDouble() ?? 0,
      rainMm: (raw['rainMm'] as num?)?.toDouble() ?? 0,
      condition: raw['condition'] as String? ?? '',
    );
  }
}

class Forecast {
  const Forecast({required this.cityName, required this.days});
  final String cityName;
  final List<ForecastDay> days;
}

/// Proxied through the backend so the weather API key never ships in the
/// client — see server/src/routes/weather.routes.ts.
class WeatherRepository {
  WeatherRepository(this._client);

  final ApiClient _client;

  Future<Weather> fetchWeather({required double lat, required double lng}) async {
    final response = await _client.get('/weather', query: {
      'lat': lat,
      'lng': lng,
    });
    if (response['success'] != true) {
      throw AppException(response['message'] as String? ?? 'Weather unavailable');
    }
    return Weather.fromJson(response['data'] as Map<String, dynamic>);
  }

  Future<Weather> fetchWeatherByCity(String city) async {
    final response = await _client.get('/weather', query: {'city': city});
    if (response['success'] != true) {
      throw AppException(response['message'] as String? ?? 'Weather unavailable');
    }
    return Weather.fromJson(response['data'] as Map<String, dynamic>);
  }

  /// Daily summaries for the next (up to) 5 days. Days the server sends in a
  /// shape this version doesn't understand are left out.
  Future<Forecast> fetchForecastByCity(String city) async {
    final response = await _client.get('/weather/forecast', query: {'city': city});
    if (response['success'] != true) {
      throw AppException(response['message'] as String? ?? 'Weather unavailable');
    }
    final data = response['data'] as Map<String, dynamic>? ?? const {};
    final rawDays = data['days'];
    return Forecast(
      cityName: data['cityName'] as String? ?? city,
      days: [
        if (rawDays is List)
          for (final raw in rawDays) ?ForecastDay.tryParse(raw),
      ],
    );
  }
}
