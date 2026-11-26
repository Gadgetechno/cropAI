import 'dart:async';
import 'dart:math';

import 'package:connectivity_plus/connectivity_plus.dart';

import 'api_client.dart';
import 'local_db.dart';

enum SyncStatus { done, offline, notSignedIn, error }

class SyncResult {
  const SyncResult(this.status, {this.uploaded = 0, this.rejected = 0, this.unconfirmed = 0, this.message});
  final SyncStatus status;
  final int uploaded;
  final int rejected;

  /// Items the server did not report on; they stay pending and are retried on the next sync.
  final int unconfirmed;
  final String? message;

  String describe() => switch (status) {
        SyncStatus.done => uploaded == 0 && rejected == 0 && unconfirmed == 0
            ? 'Everything is synced.'
            : 'Synced $uploaded scan(s)'
                '${rejected > 0 ? ', $rejected rejected by the server' : ''}'
                '${unconfirmed > 0 ? ', $unconfirmed not confirmed (will retry)' : ''}.',
        SyncStatus.offline => 'Offline. Scans are saved and will sync when you reconnect.',
        SyncStatus.notSignedIn => message ?? 'Sign in to back up scans to the cloud.',
        SyncStatus.error => message ?? 'Sync failed.',
      };
}

/// Uploads pending scan records (metadata only, never photos). Idempotent on the server, so a retry after
/// a dropped connection cannot create duplicates.
class SyncService {
  SyncService(this._db, this._api, this._tokens, {this.onChanged});

  final LocalDb _db;
  final ApiClient _api;
  final TokenStore _tokens;
  final void Function()? onChanged;

  StreamSubscription<List<ConnectivityResult>>? _sub;
  Future<SyncResult>? _inFlight;

  /// Result of the most recent sync attempt (shown in Settings).
  SyncResult? last;

  /// Sync automatically whenever connectivity returns.
  void start() {
    _sub ??= Connectivity().onConnectivityChanged.listen((results) {
      if (results.any((r) => r != ConnectivityResult.none)) syncNow();
    });
    syncNow();
  }

  Future<SyncResult> syncNow() =>
      _inFlight ??= _run().then((r) => last = r).whenComplete(() => _inFlight = null);

  Future<SyncResult> _run() async {
    if (await _tokens.read() == null) return const SyncResult(SyncStatus.notSignedIn);
    final pending = await _db.pendingScans();
    if (pending.isEmpty) return const SyncResult(SyncStatus.done);
    var uploaded = 0, rejected = 0, unconfirmed = 0;
    try {
      for (var i = 0; i < pending.length; i += 100) {
        final chunk = pending.sublist(i, min(i + 100, pending.length));
        final results = await _api.syncDiagnoses([for (final s in chunk) s.toSyncJson()]);
        final now = DateTime.now();
        final answered = <String>{};
        for (final r in results) {
          final id = r['client_id'] as String?;
          if (id == null) continue;
          answered.add(id);
          switch (r['status']) {
            case 'created' || 'duplicate':
              await _db.markSynced(id, now);
              uploaded++;
            case 'rejected':
              await _db.markRejected(id, (r['error'] as String?) ?? 'rejected');
              rejected++;
            default:
              // Unknown status (server version mismatch): keep it pending and report it.
              unconfirmed++;
          }
        }
        unconfirmed += chunk.where((s) => !answered.contains(s.clientId)).length;
      }
    } on ApiException catch (e) {
      onChanged?.call();
      if (e.unauthorized) {
        // ApiClient.onUnauthorized clears the stored token and the session asks the user to sign in again.
        return SyncResult(SyncStatus.notSignedIn,
            uploaded: uploaded, rejected: rejected, message: 'Your session expired. Sign in again to sync.');
      }
      return SyncResult(e.offline ? SyncStatus.offline : SyncStatus.error,
          uploaded: uploaded, rejected: rejected, message: e.message);
    }
    onChanged?.call();
    return SyncResult(SyncStatus.done, uploaded: uploaded, rejected: rejected, unconfirmed: unconfirmed);
  }

  void dispose() => _sub?.cancel();
}
