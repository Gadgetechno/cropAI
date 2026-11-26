import '../core/config.dart';

double? _d(Object? v) => v == null ? null : (v as num).toDouble();
DateTime _t(Object? v) => DateTime.parse(v! as String);
Map<String, dynamic> _m(Object? v) => (v as Map).cast<String, dynamic>();

/// A server value plus where it came from. `fromCache` means the network call failed and the last saved
/// copy is shown instead; the UI must say so.
class Cached<T> {
  const Cached(this.data, this.savedAt, {this.fromCache = false, this.error});
  final T data;
  final DateTime savedAt;
  final bool fromCache;
  final String? error;

  Cached<R> map<R>(R Function(T) f) => Cached<R>(f(data), savedAt, fromCache: fromCache, error: error);
}

class Farm {
  Farm(this.raw);
  final Map<String, dynamic> raw;
  String get id => raw['id'] as String;
  String get name => raw['name'] as String;
  String? get coarseLocation => raw['coarse_location'] as String?;
  double get latitude => _d(raw['coarse_latitude'])!;
  double get longitude => _d(raw['coarse_longitude'])!;
  String get timezone => raw['timezone'] as String;
  String get cropCode => raw['default_crop_code'] as String;
}

mixin WeatherMeta {
  Map<String, dynamic> get raw;
  String get sourceLabel => raw['source_label'] as String;
  bool get isDemo => raw['is_demo'] as bool;
  DateTime get fetchedAt => _t(raw['fetched_at']);
  bool get serverStale => raw['stale'] as bool;
  bool isStale(DateTime now) => serverStale || now.difference(fetchedAt) > AppConfig.weatherStaleAfter;
}

class CurrentWeather with WeatherMeta {
  CurrentWeather(this.raw);
  @override
  final Map<String, dynamic> raw;
  DateTime get observedAt => _t(raw['observed_at']);
  double? get temperatureC => _d(raw['temperature_c']);
  double? get humidity => _d(raw['relative_humidity']);
  double? get precipitationMm => _d(raw['precipitation_mm']);
  double? get windKmh => _d(raw['wind_speed_kmh']);
}

class ForecastDay {
  ForecastDay(this.raw);
  final Map<String, dynamic> raw;
  DateTime get date => DateTime.parse(raw['date'] as String);
  double? get tMin => _d(raw['t_min']);
  double? get tMax => _d(raw['t_max']);
  double? get precipitationMm => _d(raw['precipitation_mm']);
  double? get meanRh => _d(raw['mean_rh']);
  int get hours => raw['hours'] as int;
}

class Forecast with WeatherMeta {
  Forecast(this.raw);
  @override
  final Map<String, dynamic> raw;
  String get timezone => raw['timezone'] as String;
  List<ForecastDay> get days => [for (final d in raw['days'] as List) ForecastDay(_m(d))];
}

class DiseaseRisk {
  DiseaseRisk(this.raw);
  final Map<String, dynamic> raw;
  String get diseaseCode => raw['disease_code'] as String;
  String get riskLevel => raw['risk_level'] as String;
  Map<String, dynamic> get drivers => _m(raw['drivers']);
  int get favourableDays => (drivers['favourable_days'] as num?)?.toInt() ?? 0;
  int get longestRun => (drivers['longest_favourable_run'] as num?)?.toInt() ?? 0;
  List<int> get hoursPerWindow =>
      [for (final v in (drivers['favourable_hours_per_window'] as List? ?? const [])) (v as num).toInt()];
  Map<String, dynamic> get thresholds => drivers['thresholds'] == null ? const {} : _m(drivers['thresholds']);
}

class RiskResult {
  RiskResult(this.raw);
  final Map<String, dynamic> raw;
  String get status => raw['status'] as String;
  String get riskLevel => raw['risk_level'] as String;
  String? get targetDisease => raw['target_disease'] as String?;
  int get horizonDays => raw['horizon_days'] as int;
  List<DiseaseRisk> get diseases => [for (final d in raw['diseases'] as List) DiseaseRisk(_m(d))];
  String get method => raw['method'] as String;
  String get modelVersion => raw['model_version'] as String;
  String get weatherSource => raw['weather_source'] as String;
  bool get weatherIsDemo => raw['weather_is_demo'] as bool;
  bool get weatherStale => raw['weather_stale'] as bool;
  DateTime get generatedAt => _t(raw['generated_at']);
  String get disclaimer => raw['disclaimer'] as String;
}

class AlertItem {
  AlertItem(this.raw);
  final Map<String, dynamic> raw;
  String get id => raw['id'] as String;
  String get severity => raw['severity'] as String;
  String get messageKey => raw['message_key'] as String;
  Map<String, dynamic> get params => raw['params'] == null ? const {} : _m(raw['params']);
  DateTime get createdAt => _t(raw['created_at']);
  bool get isRead => raw['read_at'] != null;
}

class UserProfile {
  UserProfile(this.raw);
  final Map<String, dynamic> raw;
  String get displayName => raw['display_name'] as String;
  String? get email => raw['email'] as String?;
  bool get notificationsEnabled => raw['notifications_enabled'] as bool;
  String get minAlertSeverity => raw['min_alert_severity'] as String;
}
