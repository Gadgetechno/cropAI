class AppConfig {
  /// Override at build time, e.g.
  ///   flutter run --dart-define=API_BASE_URL=https://api.example.org
  /// The default targets a backend on the host machine from the Android emulator (debug builds only;
  /// release builds must use HTTPS).
  static const apiBaseUrl = String.fromEnvironment('API_BASE_URL', defaultValue: 'http://10.0.2.2:8000');

  static const defaultCropCode = 'tomato';

  /// Client-side staleness, in addition to the server's own `stale` flag.
  static const weatherStaleAfter = Duration(hours: 3);

  /// A cached risk result older than this is treated as "unavailable" in the decision table.
  static const riskUsableFor = Duration(hours: 24);

  /// The dashboard advisory only combines risk with a scan this recent.
  static const recentScanWindow = Duration(days: 7);
}
