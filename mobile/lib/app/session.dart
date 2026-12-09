import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../core/config.dart';
import '../data/api_client.dart';
import '../data/push.dart';
import 'providers.dart';
import 'router.dart';
import 'scan_pipeline.dart';
import 'services.dart';

final rootMessengerKey = GlobalKey<ScaffoldMessengerState>();

class Session {
  const Session({required this.signedIn, this.expired = false});
  final bool signedIn;

  /// The server rejected the stored token (expired or revoked); the UI asks the user to sign in again.
  final bool expired;
}

class SessionController extends Notifier<Session> {
  bool _backgroundStarted = false;

  AppServices get _s => ref.read(servicesProvider);

  @override
  Session build() {
    final s = ref.watch(servicesProvider);
    s.api.onUnauthorized = () => unawaited(_expire());
    return Session(signedIn: s.initiallySignedIn);
  }

  Future<void> login(String email, String password) async {
    final token = await _s.api.login(email.trim(), password);
    await _signedIn(token);
  }

  Future<void> register(String name, String email, String password) async {
    final token = await _s.api.register(email.trim(), password, name.trim());
    await _signedIn(token);
  }

  Future<void> signInWithGoogle() async {
    final webId = AppConfig.googleWebClientId.trim();
    if (webId.isEmpty) {
      throw ApiException(
        'Google sign-in requires GOOGLE_WEB_CLIENT_ID in secrets.json (your Web OAuth Client ID from Google Cloud Console).',
      );
    }
    final google = GoogleSignIn(
      scopes: const ['email'],
      serverClientId: webId,
    );
    try {
      final account = await google.signIn();
      if (account == null) {
        throw ApiException('Google sign-in was cancelled.');
      }
      final auth = await account.authentication;
      final idToken = auth.idToken;
      if (idToken == null || idToken.isEmpty) {
        throw ApiException(
          'Google did not return an ID token. Check that your Android OAuth client (package + SHA-1) and Web Client ID belong to the same Google Cloud project.',
        );
      }
      final token = await _s.api.loginWithGoogle(idToken);
      await _signedIn(token);
    } on PlatformException catch (e) {
      try {
        await google.signOut();
      } catch (_) {}
      final msg = '${e.code} ${e.message ?? ''} ${e.details ?? ''}';
      if (e.code == 'sign_in_failed' && RegExp(r'\b10\b').hasMatch(msg)) {
        throw ApiException(
          'Google OAuth config mismatch (code 10). In Google Cloud project ${webId.split('-').first}, '
          'ensure you have an Android OAuth Client ID with package "org.cropcare.cropcare" and '
          'SHA-1 "CE:C2:8E:35:19:D9:2D:05:0C:C2:72:E1:0F:70:2D:B3:12:E4:9C:61", and your email is added as a Test User.',
        );
      }
      if (e.code == 'network_error' || RegExp(r'\b7\b').hasMatch(msg)) {
        throw ApiException('Network error during Google sign-in. Check your internet connection.');
      }
      throw ApiException('Google sign-in failed (${e.code}): ${e.message ?? 'unknown error'}');
    } on ApiException {
      rethrow;
    } catch (e) {
      throw ApiException('Google sign-in failed: $e');
    }
  }

  Future<void> _signedIn(String token) async {
    await _s.tokens.write(token);
    await _s.prefs.setBool(prefGuestMode, false);
    state = const Session(signedIn: true);
    ref.invalidate(selectedFarmIdProvider);
    startBackground();
  }

  /// Starts sync (and push, if configured). Safe to call more than once.
  void startBackground() {
    if (!state.signedIn) return;
    final s = _s;
    if (!_backgroundStarted) {
      _backgroundStarted = true;
      s.sync.start();
      PushService.listen(onMessage: _onPush, onOpened: () => ref.read(routerProvider).push('/alerts'));
    } else {
      unawaited(s.sync.syncNow());
    }
    unawaited(PushService.registerIfAvailable(s.api));
  }

  void _onPush(String? title, String? body) {
    ref.invalidate(alertsProvider);
    rootMessengerKey.currentState?.showSnackBar(SnackBar(
      content: Text(body ?? title ?? 'New early-warning alert'),
      action: SnackBarAction(label: 'View', onPressed: () => ref.read(routerProvider).push('/alerts')),
    ));
  }

  Future<void> continueAsGuest() => _s.prefs.setBool(prefGuestMode, true);

  Future<void> signOut({bool deleteLocalData = false}) async {
    final s = _s;
    await s.tokens.clear();
    await s.db.clearCache();
    await s.prefs.remove(prefSelectedFarm);
    if (deleteLocalData) {
      await deleteLocalScans(s);
      ref.read(scansVersionProvider.notifier).state++;
    }
    state = const Session(signedIn: false);
    ref.invalidate(selectedFarmIdProvider);
  }

  Future<void> _expire() async {
    if (!state.signedIn) return;
    await _s.tokens.clear();
    state = const Session(signedIn: false, expired: true);
  }
}

final sessionProvider = NotifierProvider<SessionController, Session>(SessionController.new);
