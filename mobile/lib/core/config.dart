class AppConfig {
  /// Override at build time via `--dart-define-from-file=secrets.json`.
  static const apiBaseUrl = String.fromEnvironment('API_BASE_URL', defaultValue: 'http://10.0.2.2:8000');

  /// AI Vision configuration (loaded at compile time from secrets.json; never logged or committed).
  static const aiApiKey = String.fromEnvironment('AI_API_KEY', defaultValue: '');
  static const aiBaseUrl = String.fromEnvironment('AI_BASE_URL', defaultValue: '');
  static const aiModel = String.fromEnvironment('AI_MODEL', defaultValue: '');

  /// Google Sign-In OAuth Web Client ID (used as serverClientId to receive a backend-verifiable ID token).
  static const googleWebClientId = String.fromEnvironment('GOOGLE_WEB_CLIENT_ID', defaultValue: '');

  /// Supabase project configuration (loaded at compile time from secrets.json).
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL', defaultValue: '');
  static const supabasePublishableKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY', defaultValue: '');

  static const defaultCropCode = 'plantdoc';

  /// Client-side staleness, in addition to the server's own `stale` flag.
  static const weatherStaleAfter = Duration(hours: 3);

  /// A cached risk result older than this is treated as "unavailable" in the decision table.
  static const riskUsableFor = Duration(hours: 24);

  /// The dashboard advisory only combines risk with a scan this recent.
  static const recentScanWindow = Duration(days: 7);

  /// Allows HTTPS everywhere, and HTTP only on localhost or private Wi-Fi LAN ranges (10/8, 172.16/12, 192.168/16).
  static bool isAllowedServerUrl(String url, {required bool releaseMode}) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || !uri.hasAuthority) return false;
    if (uri.scheme == 'https') return true;
    if (uri.scheme != 'http') return false;
    if (!releaseMode) return true;
    final host = uri.host.toLowerCase();
    if (host == 'localhost' || host == '127.0.0.1' || host == '10.0.2.2' || host.endsWith('.local')) {
      return true;
    }
    final parts = host.split('.');
    if (parts.length == 4) {
      final a = int.tryParse(parts[0]);
      final b = int.tryParse(parts[1]);
      final c = int.tryParse(parts[2]);
      final d = int.tryParse(parts[3]);
      if (a != null && b != null && c != null && d != null && a >= 0 && b >= 0 && c >= 0 && d >= 0 && d <= 255) {
        if (a == 10 || a == 127) return true;
        if (a == 192 && b == 168) return true;
        if (a == 172 && b >= 16 && b <= 31) return true;
      }
    }
    return false;
  }
}
