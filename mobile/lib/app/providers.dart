import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../core/config.dart';
import '../data/local_db.dart';
import '../data/models.dart';
import '../data/repository.dart';
import 'services.dart';
import 'session.dart';

final repoProvider = Provider<Repository>((ref) => ref.watch(servicesProvider).repo);

class SelectedFarmId extends Notifier<String?> {
  @override
  String? build() => ref.watch(servicesProvider).prefs.getString(prefSelectedFarm);

  Future<void> select(String? id) async {
    final prefs = ref.read(servicesProvider).prefs;
    if (id == null) {
      await prefs.remove(prefSelectedFarm);
    } else {
      await prefs.setString(prefSelectedFarm, id);
    }
    state = id;
  }
}

final selectedFarmIdProvider = NotifierProvider<SelectedFarmId, String?>(SelectedFarmId.new);

bool _signedIn(Ref ref) => ref.watch(sessionProvider.select((s) => s.signedIn));

final farmsProvider = FutureProvider.autoDispose<Cached<List<Farm>>>((ref) async {
  if (!_signedIn(ref)) return Cached<List<Farm>>(const [], DateTime.now());
  final s = ref.watch(servicesProvider);
  if (await s.tokens.read() == null) return Cached<List<Farm>>(const [], DateTime.now());
  return ref.watch(repoProvider).farms();
});

/// The selected farm, falling back to the first one. Null when the user has no farm (or is signed out).
final currentFarmProvider = FutureProvider.autoDispose<Farm?>((ref) async {
  final farms = (await ref.watch(farmsProvider.future)).data;
  final id = ref.watch(selectedFarmIdProvider);
  return farms.where((f) => f.id == id).firstOrNull ?? farms.firstOrNull;
});

final currentWeatherProvider = FutureProvider.autoDispose.family<Cached<CurrentWeather>, String>(
    (ref, farmId) => ref.watch(repoProvider).currentWeather(farmId));

final forecastProvider = FutureProvider.autoDispose.family<Cached<Forecast>, String>(
    (ref, farmId) => ref.watch(repoProvider).forecast(farmId));

/// Calling this also lets the server raise early-warning alerts from live weather.
final riskProvider = FutureProvider.autoDispose.family<Cached<RiskResult>, String>((ref, farmId) {
  final crop = ref.watch(servicesProvider).labels.cropCode;
  return ref.watch(repoProvider).risk(farmId, cropCode: crop == 'plantdoc' ? 'tomato' : crop);
});

final alertsProvider = FutureProvider.autoDispose<Cached<List<AlertItem>>>((ref) async {
  if (!_signedIn(ref)) return Cached<List<AlertItem>>(const [], DateTime.now());
  final s = ref.watch(servicesProvider);
  if (await s.tokens.read() == null) return Cached<List<AlertItem>>(const [], DateTime.now());
  return ref.watch(repoProvider).alerts();
});

final profileProvider = FutureProvider.autoDispose<Cached<UserProfile>?>((ref) async {
  if (!_signedIn(ref)) return null;
  final s = ref.watch(servicesProvider);
  if (await s.tokens.read() != null) {
    try {
      return await ref.watch(repoProvider).profile();
    } catch (_) {}
  }
  if (s.supabaseReady) {
    final user = sb.Supabase.instance.client.auth.currentUser;
    if (user != null) {
      final meta = user.userMetadata ?? const <String, dynamic>{};
      final email = user.email;
      final name = (meta['full_name'] ??
              meta['name'] ??
              meta['display_name'] ??
              (email != null && email.contains('@') ? email.split('@').first : 'Farmer'))
          .toString()
          .trim();
      return Cached(
        UserProfile({
          'id': user.id,
          'email': email,
          'display_name': name.isNotEmpty ? name : 'Farmer',
          'preferred_language': 'en',
          'notifications_enabled': false,
          'min_alert_severity': 'moderate',
        }),
        DateTime.now(),
      );
    }
  }
  return ref.watch(repoProvider).profile();
});

final scansProvider = FutureProvider.autoDispose<List<ScanRecord>>((ref) {
  ref.watch(scansVersionProvider);
  return ref.watch(servicesProvider).db.scans();
});

final scanProvider = FutureProvider.autoDispose.family<ScanRecord?, String>((ref, id) {
  ref.watch(scansVersionProvider);
  return ref.watch(servicesProvider).db.scan(id);
});

final pendingSyncCountProvider = FutureProvider.autoDispose<int>((ref) {
  ref.watch(scansVersionProvider);
  return ref.watch(servicesProvider).db.pendingCount();
});

/// Risk state for the decision table: a recent, successful result, otherwise “unavailable”.
String riskStateOf(RiskResult? r, DateTime now) {
  if (r == null || r.status != 'ok') return 'unavailable';
  if (now.difference(r.generatedAt) > AppConfig.riskUsableFor) return 'unavailable';
  return r.riskLevel;
}

final currentRiskStateProvider = Provider.autoDispose<String>((ref) {
  if (!_signedIn(ref)) return 'unavailable';
  final farm = ref.watch(currentFarmProvider).valueOrNull;
  if (farm == null) return 'unavailable';
  return riskStateOf(ref.watch(riskProvider(farm.id)).valueOrNull?.data, DateTime.now());
});

const prefThemeMode = 'theme_mode';

class ThemeModeController extends Notifier<ThemeMode> {
  @override
  ThemeMode build() {
    final v = ref.watch(servicesProvider).prefs.getString(prefThemeMode);
    return switch (v) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  Future<void> setMode(ThemeMode mode) async {
    final v = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
    await ref.read(servicesProvider).prefs.setString(prefThemeMode, v);
    state = mode;
  }
}

final themeModeProvider = NotifierProvider<ThemeModeController, ThemeMode>(ThemeModeController.new);
