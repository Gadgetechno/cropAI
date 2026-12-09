import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../core/config.dart';
import '../data/api_client.dart';
import '../data/push.dart';
import 'providers.dart';
import 'router.dart';
import 'scan_pipeline.dart';
import 'services.dart';

const supabaseRedirectUrl = 'org.cropcare.cropcare://login-callback/';

final rootMessengerKey = GlobalKey<ScaffoldMessengerState>();

class Session {
  const Session({required this.signedIn, this.expired = false});
  final bool signedIn;

  /// The server rejected the stored token (expired or revoked); the UI asks the user to sign in again.
  final bool expired;
}

class SessionController extends Notifier<Session> {
  bool _backgroundStarted = false;
  StreamSubscription<sb.AuthState>? _authSub;

  AppServices get _s => ref.read(servicesProvider);

  @override
  Session build() {
    final s = ref.watch(servicesProvider);
    s.api.onUnauthorized = () => unawaited(_expire());
    _authSub?.cancel();
    if (s.supabaseReady) {
      final auth = sb.Supabase.instance.client.auth;
      _authSub = auth.onAuthStateChange.listen((data) {
        final sbSession = data.session;
        if (sbSession != null &&
            (data.event == sb.AuthChangeEvent.signedIn ||
                data.event == sb.AuthChangeEvent.tokenRefreshed ||
                data.event == sb.AuthChangeEvent.initialSession ||
                data.event == sb.AuthChangeEvent.userUpdated)) {
          unawaited(_onSupabaseSession(sbSession));
        } else if (data.event == sb.AuthChangeEvent.signedOut) {
          unawaited(_handleSupabaseSignedOut());
        }
      });
      ref.onDispose(() => _authSub?.cancel());
      if (auth.currentSession != null) {
        unawaited(_onSupabaseSession(auth.currentSession!));
      }
    }
    return Session(signedIn: s.initiallySignedIn);
  }

  Future<void> _onSupabaseSession(sb.Session sbSession) async {
    final user = sbSession.user;
    final meta = user.userMetadata ?? const <String, dynamic>{};
    final email = user.email;
    final displayName = (meta['full_name'] ??
            meta['name'] ??
            meta['display_name'] ??
            (email != null && email.contains('@') ? email.split('@').first : 'Farmer'))
        .toString()
        .trim();

    await _s.db.putJson('me', {
      'id': user.id,
      'email': email,
      'display_name': displayName.isNotEmpty ? displayName : 'Farmer',
      'preferred_language': 'en',
      'notifications_enabled': false,
      'min_alert_severity': 'moderate',
    });
    await _s.prefs.setBool(prefGuestMode, false);
    if (!state.signedIn) {
      state = const Session(signedIn: true);
    }
    ref.invalidate(profileProvider);
    ref.invalidate(selectedFarmIdProvider);

    // Best-effort token exchange with local/LAN FastAPI server (never fails sign-in if server is off).
    await _syncBackendWithSupabase(sbSession.accessToken);
  }

  Future<void> _syncBackendWithSupabase(String sbAccessToken) async {
    try {
      final token = await _s.api.loginWithSupabase(sbAccessToken);
      await _s.tokens.write(token);
      startBackground();
    } catch (_) {
      // Backend may be offline or configured without Supabase exchange; Supabase auth still works.
    }
  }

  Future<void> _handleSupabaseSignedOut() async {
    if (await _s.tokens.read() == null && state.signedIn) {
      state = const Session(signedIn: false);
      ref.invalidate(selectedFarmIdProvider);
    }
  }

  Future<void> login(String email, String password) async {
    final cleanEmail = email.trim();
    if (_s.supabaseReady) {
      try {
        final res = await sb.Supabase.instance.client.auth.signInWithPassword(
          email: cleanEmail,
          password: password,
        );
        if (res.session != null) {
          await _onSupabaseSession(res.session!);
          return;
        }
      } on sb.AuthException catch (e) {
        final lower = e.message.toLowerCase();
        if (lower.contains('confirm')) {
          throw ApiException('Please confirm your email from the link in your inbox before signing in.');
        }
        // Fallback once to legacy local FastAPI account if reachable.
        try {
          final token = await _s.api.login(cleanEmail, password);
          await _signedIn(token);
          return;
        } on ApiException {
          throw ApiException(e.message);
        }
      }
    }
    final token = await _s.api.login(cleanEmail, password);
    await _signedIn(token);
  }

  Future<void> register(String name, String email, String password) async {
    final cleanEmail = email.trim();
    final cleanName = name.trim();
    if (_s.supabaseReady) {
      try {
        final res = await sb.Supabase.instance.client.auth.signUp(
          email: cleanEmail,
          password: password,
          data: {'full_name': cleanName, 'display_name': cleanName},
        );
        if (res.session != null) {
          await _onSupabaseSession(res.session!);
          return;
        }
        if (res.user != null) {
          throw ApiException(
            'Account created! Please check your email inbox to confirm your address, then tap Sign In.',
          );
        }
      } on sb.AuthException catch (e) {
        throw ApiException(e.message);
      }
    }
    final token = await _s.api.register(cleanEmail, password, cleanName);
    await _signedIn(token);
  }

  /// Starts Google sign-in via Supabase PKCE OAuth (no Android SHA-1 issues), with native fallback.
  /// Returns `true` if sign-in completed immediately, or `false` if browser OAuth was launched
  /// and will complete via deep link callback (`org.cropcare.cropcare://login-callback/`).
  Future<bool> signInWithGoogle() async {
    if (_s.supabaseReady) {
      try {
        final launched = await sb.Supabase.instance.client.auth.signInWithOAuth(
          sb.OAuthProvider.google,
          redirectTo: supabaseRedirectUrl,
          authScreenLaunchMode: sb.LaunchMode.externalApplication,
        );
        if (!launched) {
          throw ApiException('Could not open the browser for Google sign-in.');
        }
        return false;
      } on sb.AuthException catch (e) {
        final lower = e.message.toLowerCase();
        if (lower.contains('not enabled') || lower.contains('unsupported provider')) {
          return _tryNativeGoogleFallback(
            missingSupabaseProviderMsg:
                'Enable Google in Supabase Dashboard -> Authentication -> Providers -> Google, '
                'and add "$supabaseRedirectUrl" to URL Configuration -> Redirect URLs.',
          );
        }
        throw ApiException('Google sign-in failed: ${e.message}');
      }
    }
    return _tryNativeGoogleFallback();
  }

  Future<bool> _tryNativeGoogleFallback({String? missingSupabaseProviderMsg}) async {
    final webId = AppConfig.googleWebClientId.trim();
    if (webId.isEmpty) {
      throw ApiException(
        missingSupabaseProviderMsg ??
            'Google sign-in requires Supabase Google provider or GOOGLE_WEB_CLIENT_ID.',
      );
    }
    final google = GoogleSignIn(scopes: const ['email'], serverClientId: webId);
    try {
      final account = await google.signIn();
      if (account == null) {
        throw ApiException('Google sign-in was cancelled.');
      }
      final auth = await account.authentication;
      final idToken = auth.idToken;
      if (idToken == null || idToken.isEmpty) {
        throw ApiException(missingSupabaseProviderMsg ?? 'Google did not return an ID token.');
      }
      if (_s.supabaseReady) {
        final res = await sb.Supabase.instance.client.auth.signInWithIdToken(
          provider: sb.OAuthProvider.google,
          idToken: idToken,
          accessToken: auth.accessToken,
        );
        if (res.session != null) {
          await _onSupabaseSession(res.session!);
          return true;
        }
      }
      final token = await _s.api.loginWithGoogle(idToken);
      await _signedIn(token);
      return true;
    } on PlatformException catch (e) {
      try {
        await google.signOut();
      } catch (_) {}
      final msg = '${e.code} ${e.message ?? ''} ${e.details ?? ''}';
      if (e.code == 'sign_in_failed' && RegExp(r'\b10\b').hasMatch(msg)) {
        throw ApiException(
          missingSupabaseProviderMsg ??
              'Google Android OAuth mismatch (code 10). Enable Google OAuth in Supabase Dashboard or add '
                  'Android OAuth Client (package org.cropcare.cropcare + release SHA-1) in Google Cloud Console.',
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
    if (s.supabaseReady) {
      try {
        await sb.Supabase.instance.client.auth.signOut();
      } catch (_) {}
    }
    try {
      await GoogleSignIn().signOut();
    } catch (_) {}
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
    if (_s.supabaseReady) {
      final sbSession = sb.Supabase.instance.client.auth.currentSession;
      if (sbSession != null) {
        unawaited(_syncBackendWithSupabase(sbSession.accessToken));
        return;
      }
    }
    state = const Session(signedIn: false, expired: true);
  }
}

final sessionProvider = NotifierProvider<SessionController, Session>(SessionController.new);
