import 'api_client.dart';
import 'local_db.dart';
import 'models.dart';

/// Server data with an offline fallback: the last successful response is kept in the local DB and
/// returned (flagged `fromCache`) only when the server cannot be reached or fails. Nothing is invented.
class Repository {
  Repository(this._db, this._api);

  final LocalDb _db;
  final ApiClient _api;

  Future<Cached<Map<String, dynamic>>> _cached(String key, Future<Map<String, dynamic>> Function() fetch) async {
    try {
      final value = await fetch();
      await _db.putJson(key, value);
      return Cached(value, DateTime.now());
    } on ApiException catch (e) {
      // Never mask auth, validation or not-found errors with old data.
      final serverUnreachable = e.offline || (e.statusCode != null && e.statusCode! >= 500);
      if (!serverUnreachable) rethrow;
      final hit = await _db.getJson(key);
      if (hit == null) rethrow;
      return Cached(hit.$1, hit.$2.toLocal(), fromCache: true, error: e.message);
    }
  }

  static List<Map<String, dynamic>> _items(Map<String, dynamic> m) =>
      [for (final x in m['items'] as List) (x as Map).cast<String, dynamic>()];

  // ---- farms
  Future<Cached<List<Farm>>> farms() async =>
      (await _cached('farms', () async => <String, dynamic>{'items': await _api.farms()}))
          .map((m) => [for (final f in _items(m)) Farm(f)]);

  Future<Farm> createFarm({
    required String name,
    required double latitude,
    required double longitude,
    required String timezone,
    String? coarseLocation,
    required String cropCode,
  }) async =>
      Farm(await _api.createFarm({
        'name': name,
        'latitude': latitude,
        'longitude': longitude,
        'timezone': timezone,
        if (coarseLocation != null && coarseLocation.isNotEmpty) 'coarse_location': coarseLocation,
        'default_crop_code': cropCode,
      }));

  Future<void> deleteFarm(String id) => _api.deleteFarm(id);

  // ---- weather / risk
  Future<Cached<CurrentWeather>> currentWeather(String farmId) async =>
      (await _cached('weather_current:$farmId', () => _api.currentWeather(farmId))).map(CurrentWeather.new);

  Future<Cached<Forecast>> forecast(String farmId) async =>
      (await _cached('weather_forecast:$farmId', () => _api.forecast(farmId))).map(Forecast.new);

  /// A cached risk result keeps its original `generated_at`, so callers can tell how old it is.
  Future<Cached<RiskResult>> risk(String farmId, {required String cropCode}) async =>
      (await _cached('risk:$farmId:$cropCode', () => _api.predictRisk(farmId, cropCode: cropCode)))
          .map(RiskResult.new);

  // ---- alerts
  Future<Cached<List<AlertItem>>> alerts() async =>
      (await _cached('alerts', () async => <String, dynamic>{'items': await _api.alerts()}))
          .map((m) => [for (final a in _items(m)) AlertItem(a)]);

  Future<void> markAlertRead(String id) => _api.markAlertRead(id);

  // ---- profile
  Future<Cached<UserProfile>> profile() async => (await _cached('me', _api.me)).map(UserProfile.new);

  Future<UserProfile> updateProfile(Map<String, dynamic> changes) async {
    final m = await _api.updateMe(changes);
    await _db.putJson('me', m);
    return UserProfile(m);
  }

  Future<void> deleteAccount() => _api.deleteMe();
}
