import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/config.dart';
import '../data/api_client.dart';
import '../data/local_db.dart';
import '../data/repository.dart';
import '../data/sync_service.dart';
import '../domain/decision_engine.dart';
import '../domain/knowledge_base.dart';
import '../domain/label_map.dart';
import '../ml/classifier.dart';

const prefOnboardingDone = 'onboarding_done';
const prefGuestMode = 'guest_mode';
const prefSelectedFarm = 'selected_farm_id';

/// Everything the app needs at runtime, created once during the splash screen.
class AppServices {
  AppServices({
    required this.prefs,
    required this.db,
    required this.tokens,
    required this.api,
    required this.repo,
    required this.classifier,
    required this.labels,
    required this.decisions,
    required this.knowledgeBase,
    required this.sync,
    required this.initiallySignedIn,
  });

  final SharedPreferences prefs;
  final LocalDb db;
  final TokenStore tokens;
  final ApiClient api;
  final Repository repo;
  final Classifier classifier;
  final LabelMap labels;
  final DecisionEngine decisions;
  final KnowledgeBase knowledgeBase;
  final SyncService sync;
  final bool initiallySignedIn;
}

/// Bumped whenever local scan records change so that history views reload.
final scansVersionProvider = StateProvider<int>((ref) => 0);

Future<bool> _hasToken(TokenStore tokens) async {
  try {
    return await tokens.read() != null;
  } catch (e) {
    // A corrupted keystore entry (e.g. after a backup restore) must not block start-up.
    debugPrint('Token store unreadable, signing out: $e');
    try {
      await tokens.clear();
    } catch (_) {
      // Nothing else can be done; the user simply signs in again.
    }
    return false;
  }
}

final bootstrapProvider = FutureProvider<AppServices>((ref) async {
  final prefs = await SharedPreferences.getInstance();
  final db = await LocalDb.open();
  final tokens = TokenStore();
  final api = ApiClient(tokens);
  final labels = await LabelMap.loadFromAssets(AppConfig.defaultCropCode);
  final decisions = await DecisionEngine.loadFromAssets();
  final knowledgeBase = await KnowledgeBase.loadFromAssets();
  var classifier = await Classifier.load();
  final expected11 = [...labels.codes, 'not_a_tomato_leaf'];
  if (!listEquals(classifier.meta.labels, labels.codes) &&
      !listEquals(classifier.meta.labels, expected11)) {
    classifier = Classifier.disabled(
        classifier, 'The installed model uses different labels from the app (${classifier.meta.modelVersion}).');
  }
  final sync = SyncService(db, api, tokens, onChanged: () => ref.read(scansVersionProvider.notifier).state++);
  final services = AppServices(
    prefs: prefs,
    db: db,
    tokens: tokens,
    api: api,
    repo: Repository(db, api),
    classifier: classifier,
    labels: labels,
    decisions: decisions,
    knowledgeBase: knowledgeBase,
    sync: sync,
    initiallySignedIn: await _hasToken(tokens),
  );
  ref.onDispose(() {
    sync.dispose();
    classifier.dispose();
  });
  return services;
});

/// Only read after the splash screen finished (the router redirects to /splash until then).
final servicesProvider = Provider<AppServices>((ref) => ref.watch(bootstrapProvider).requireValue);
