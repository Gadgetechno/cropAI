import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/app.dart';
import 'core/config.dart';
import 'data/push.dart';

bool _supabaseReady = false;
bool get isSupabaseReady => _supabaseReady;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (AppConfig.supabaseUrl.isNotEmpty && AppConfig.supabasePublishableKey.isNotEmpty) {
    try {
      await Supabase.initialize(
        url: AppConfig.supabaseUrl,
        publishableKey: AppConfig.supabasePublishableKey,
        authOptions: const FlutterAuthClientOptions(authFlowType: AuthFlowType.pkce),
      );
      _supabaseReady = true;
    } catch (_) {
      _supabaseReady = false;
    }
  }
  // Optional: without google-services.json this fails quietly and push stays disabled.
  await PushService.init();
  runApp(const ProviderScope(child: CropCareApp()));
}
