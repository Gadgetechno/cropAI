import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'data/push.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Optional: without google-services.json this fails quietly and push stays disabled.
  await PushService.init();
  runApp(const ProviderScope(child: CropCareApp()));
}
