class AppConfig {
  /// Backend API URL (provided by Render/Railway deployment)
  /// For local testing: http://10.0.2.2:8000 (Android emulator)
  /// For production: https://your-app-name.onrender.com
  static const apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://cropai-lby9.onrender.com',
  );
  
  /// Supabase credentials
  static const supabaseUrl = 'https://pcdkcqctkfgpoknjsiet.supabase.co';
  static const supabaseAnonKey = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InBjZGtjcWN0a2ZncG9rbmpzaWV0Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NjEzNzMxMTAsImV4cCI6MjA3Njk0OTExMH0._VMuAuo6JOxXw048rKstwdWQNyzzdFVOnXZs9Ei_jJ8';  
  
  static const defaultCropCode = 'tomato';

  /// Supported crops in the app
  static const supportedCrops = ['tomato', 'potato', 'rice'];
  
  static const cropDisplayNames = {
    'tomato': 'Tomato',
    'potato': 'Potato',
    'rice': 'Rice',
  };

  /// Client-side staleness, in addition to the server's own `stale` flag.
  static const weatherStaleAfter = Duration(hours: 3);

  /// A cached risk result older than this is treated as "unavailable" in the decision table.
  static const riskUsableFor = Duration(hours: 24);

  /// The dashboard advisory only combines risk with a scan this recent.
  static const recentScanWindow = Duration(days: 7);
}
