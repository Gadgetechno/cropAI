import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../core/strings.dart';
import 'api_client.dart';

/// Firebase Cloud Messaging is optional. Without android/app/google-services.json (from `flutterfire
/// configure`) initialisation fails and push stays disabled; every other feature keeps working, and
/// alerts are still listed in the Alerts screen whenever the app refreshes risk.
class PushService {
  static bool _ready = false;
  static bool get available => _ready;

  static bool _listening = false;
  static StreamSubscription<String>? _refreshSub;

  static Future<void> init() async {
    try {
      await Firebase.initializeApp();
      _ready = true;
    } catch (e) {
      debugPrint('Push notifications disabled: $e');
    }
  }

  /// Asks for notification permission (Android 13+), registers this device and keeps the server's copy
  /// of the token current when Firebase rotates it.
  static Future<void> registerIfAvailable(ApiClient api) async {
    if (!_ready) return;
    try {
      await FirebaseMessaging.instance.requestPermission();
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null && token.length >= 20) await api.registerDevice(token);
      _refreshSub ??= FirebaseMessaging.instance.onTokenRefresh.listen((t) {
        if (t.length < 20) return;
        api.registerDevice(t).catchError((Object e) => debugPrint('Push token refresh not sent: $e'));
      });
    } catch (e) {
      debugPrint('Push registration skipped: $e');
    }
  }

  /// Human-readable text for a (possibly data-only) alert message sent by the backend.
  static String describe(RemoteMessage m) {
    final body = m.notification?.body;
    if (body != null) return body;
    final key = m.data['message_key'] as String?;
    if (key == null) return 'New early-warning alert';
    return S.alertMessage(key, m.data);
  }

  static void listen({required void Function(String? title, String? body) onMessage, required void Function() onOpened}) {
    if (!_ready || _listening) return;
    _listening = true;
    FirebaseMessaging.onMessage.listen((m) => onMessage(m.notification?.title, describe(m)));
    FirebaseMessaging.onMessageOpenedApp.listen((_) => onOpened());
    FirebaseMessaging.instance.getInitialMessage().then((m) {
      if (m != null) onOpened();
    }).catchError((Object e) {
      debugPrint('Initial push message unavailable: $e');
    });
  }
}
