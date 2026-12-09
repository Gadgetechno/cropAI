import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../core/config.dart';

/// Access token in the platform keystore (Android: EncryptedSharedPreferences), never in plain prefs.
class TokenStore {
  static const _key = 'cropcare_access_token';
  final _storage = const FlutterSecureStorage(aOptions: AndroidOptions(encryptedSharedPreferences: true));

  Future<String?> read() => _storage.read(key: _key);
  Future<void> write(String token) => _storage.write(key: _key, value: token);
  Future<void> clear() => _storage.delete(key: _key);

  Future<String?> readSecret(String key) => _storage.read(key: key);
  Future<void> writeSecret(String key, String? value) =>
      (value == null || value.isEmpty) ? _storage.delete(key: key) : _storage.write(key: key, value: value);
}

class ApiException implements Exception {
  ApiException(this.message, {this.statusCode, this.offline = false});
  final String message;
  final int? statusCode;
  final bool offline;
  bool get unauthorized => statusCode == 401;
  @override
  String toString() => message;
}

class ApiClient {
  ApiClient(this._tokens, {String? baseUrl, Dio? dio}) : _dio = dio ?? Dio() {
    _setUrl(baseUrl ?? AppConfig.apiBaseUrl);
    _dio.options
      ..connectTimeout = const Duration(seconds: 10)
      ..sendTimeout = const Duration(seconds: 20)
      ..receiveTimeout = const Duration(seconds: 20);
    _dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) async {
      final token = await _tokens.read();
      if (token != null) options.headers['Authorization'] = 'Bearer $token';
      handler.next(options);
    }));
  }

  final Dio _dio;
  final TokenStore _tokens;
  late String _rawBaseUrl;
  late bool _insecure;

  String get currentBaseUrl => _rawBaseUrl;

  void updateBaseUrl(String baseUrl) => _setUrl(baseUrl);

  void _setUrl(String raw) {
    final cleaned = raw.trim().replaceAll(RegExp(r'/+$'), '');
    _rawBaseUrl = cleaned;
    _insecure = !AppConfig.isAllowedServerUrl(cleaned, releaseMode: kReleaseMode);
    _dio.options.baseUrl = '$cleaned/api/v1';
  }

  /// Called when an authenticated request is rejected with 401 (expired or revoked token).
  void Function()? onUnauthorized;

  Future<dynamic> _req(String method, String path, {Object? body, Map<String, dynamic>? query}) async {
    if (_insecure) {
      throw ApiException('Public non-HTTPS URLs are not allowed in release builds. Use HTTPS or a local Wi-Fi IP.');
    }
    try {
      final r = await _dio.request<dynamic>(path, data: body, queryParameters: query, options: Options(method: method));
      return r.data;
    } on DioException catch (e) {
      final code = e.response?.statusCode;
      if (code == null) throw ApiException('No connection to the CropCare server.', offline: true);
      // Login itself legitimately returns 401 for a wrong password; that is not an expired session.
      if (code == 401 && !path.startsWith('/auth/')) onUnauthorized?.call();
      throw ApiException(_detail(e.response?.data) ?? 'Server error ($code).', statusCode: code);
    }
  }

  static String? _detail(Object? data) {
    if (data is! Map) return null;
    final d = data['detail'];
    if (d is String) return d;
    if (d is Map && d['message'] is String) return d['message'] as String;
    if (d is List && d.isNotEmpty && d.first is Map) return (d.first as Map)['msg']?.toString();
    return null;
  }

  static Map<String, dynamic> _map(Object? d) => (d as Map).cast<String, dynamic>();
  static List<Map<String, dynamic>> _list(Object? d) => [for (final x in d as List) _map(x)];

  // ---- auth / profile
  Future<String> register(String email, String password, String displayName) async => _map(await _req(
      'POST', '/auth/register',
      body: {'email': email, 'password': password, 'display_name': displayName}))['access_token'] as String;

  Future<String> login(String email, String password) async =>
      _map(await _req('POST', '/auth/login', body: {'email': email, 'password': password}))['access_token'] as String;

  Future<String> loginWithGoogle(String idToken) async =>
      _map(await _req('POST', '/auth/google', body: {'id_token': idToken}))['access_token'] as String;

  Future<String> loginWithSupabase(String accessToken) async =>
      _map(await _req('POST', '/auth/supabase', body: {'access_token': accessToken}))['access_token'] as String;

  Future<Map<String, dynamic>> me() async => _map(await _req('GET', '/me'));
  Future<Map<String, dynamic>> updateMe(Map<String, dynamic> changes) async =>
      _map(await _req('PATCH', '/me', body: changes));
  Future<void> deleteMe() => _req('DELETE', '/me');

  // ---- farms
  Future<List<Map<String, dynamic>>> farms() async => _list(await _req('GET', '/farms'));
  Future<Map<String, dynamic>> createFarm(Map<String, dynamic> body) async =>
      _map(await _req('POST', '/farms', body: body));
  Future<void> deleteFarm(String id) => _req('DELETE', '/farms/$id');

  // ---- weather / risk
  Future<Map<String, dynamic>> currentWeather(String farmId) async =>
      _map(await _req('GET', '/weather/current', query: {'farm_id': farmId}));
  Future<Map<String, dynamic>> forecast(String farmId) async =>
      _map(await _req('GET', '/weather/forecast', query: {'farm_id': farmId}));
  Future<Map<String, dynamic>> predictRisk(String farmId, {String cropCode = 'tomato', int horizonDays = 5}) async =>
      _map(await _req('POST', '/risk/predict',
          body: {'farm_id': farmId, 'crop_code': cropCode, 'horizon_days': horizonDays}));

  // ---- alerts / devices
  Future<List<Map<String, dynamic>>> alerts() async => _list(await _req('GET', '/alerts'));
  Future<void> markAlertRead(String id) => _req('POST', '/alerts/$id/read');
  Future<void> registerDevice(String fcmToken) =>
      _req('POST', '/devices', body: {'platform': 'android', 'fcm_token': fcmToken});

  // ---- diagnoses
  Future<List<Map<String, dynamic>>> syncDiagnoses(List<Map<String, dynamic>> items) async =>
      _list(_map(await _req('POST', '/diagnoses/sync', body: {'items': items}))['results']);

  /// Cloud history (metadata only). Returns the page and the cursor for the next one (null at the end).
  Future<(List<Map<String, dynamic>>, String?)> diagnoses({int limit = 50, String? before}) async {
    final m = _map(await _req('GET', '/diagnoses', query: {'limit': limit, if (before != null) 'before': before}));
    return (_list(m['items']), m['next_before'] as String?);
  }

  // ---- assistant
  Future<Map<String, dynamic>> assistantChat({
    required String message,
    String cropCode = 'tomato',
    String? predictedClass,
    double? confidence,
    bool? abstained,
    String? riskLevel,
    List<Map<String, String>> history = const [],
  }) async =>
      _map(await _req('POST', '/assistant/chat', body: {
        'message': message,
        'crop_code': cropCode,
        if (predictedClass != null) 'predicted_class': predictedClass,
        if (confidence != null) 'confidence': confidence,
        if (abstained != null) 'abstained': abstained,
        if (riskLevel != null) 'risk_level': riskLevel,
        'history': history,
      }));
}
