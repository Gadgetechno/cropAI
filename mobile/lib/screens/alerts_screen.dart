import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../core/strings.dart';
import '../core/theme.dart';

class AlertsScreen extends ConsumerWidget {
  const AlertsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final alertsAsync = ref.watch(alertsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Early Warning Alerts', style: TextStyle(fontWeight: FontWeight.w700)),
        surfaceTintColor: Colors.transparent,
      ),
      body: alertsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.riskHigh.withAlpha(20),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(Icons.error_outline, size: 48, color: AppColors.riskHigh),
              ),
              const SizedBox(height: 16),
              Text('Could not load alerts',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              Text('$e', style: TextStyle(fontSize: 12, color: AppColors.neutral)),
            ],
          ),
        ),
        data: (cached) {
          final alerts = cached.data;
          if (alerts.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.greenSoft,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Icon(Icons.notifications_none,
                          size: 56, color: AppColors.green.withAlpha(150)),
                    ),
                    const SizedBox(height: 16),
                    Text('No alerts yet',
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    Text('Weather-based disease risk alerts will appear here.',
                        style: TextStyle(color: AppColors.neutral, fontSize: 14),
                        textAlign: TextAlign.center),
                  ],
                ),
              ),
            );
          }
          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(alertsProvider),
            child: ListView.builder(
              padding: const EdgeInsets.all(14),
              itemCount: alerts.length,
              itemBuilder: (_, i) => _AlertTile(alert: alerts[i], ref: ref),
            ),
          );
        },
      ),
    );
  }
}

class _AlertTile extends StatelessWidget {
  const _AlertTile({required this.alert, required this.ref});
  final dynamic alert;
  final WidgetRef ref;

  @override
  Widget build(BuildContext context) {
    final severity = alert.severity as String;
    final color = switch (severity) {
      'high' => AppColors.riskHigh,
      'moderate' => AppColors.riskModerate,
      _ => AppColors.riskLow,
    };
    final message = S.alertMessage(alert.messageKey, alert.params);
    final isRead = alert.isRead as bool;

    return Card(
      color: isRead ? Colors.white : color.withAlpha(12),
      elevation: 2,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        leading: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: color.withAlpha(25),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            severity == 'high' ? Icons.warning_amber : Icons.info_outline,
            color: color,
            size: 24,
          ),
        ),
        title: Text(message,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
        subtitle: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: color.withAlpha(20),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(S.riskLevel(severity),
                  style: TextStyle(
                      color: color, fontSize: 10, fontWeight: FontWeight.w700)),
            ),
            const SizedBox(width: 10),
            Text(_timeAgo(alert.createdAt),
                style: TextStyle(fontSize: 11, color: AppColors.neutral, fontWeight: FontWeight.w500)),
          ],
        ),
        trailing: isRead
            ? null
            : Container(
                decoration: BoxDecoration(
                  color: AppColors.green.withAlpha(25),
                  shape: BoxShape.circle,
                ),
                child: IconButton(
                  icon: const Icon(Icons.done, size: 18, color: AppColors.green),
                  tooltip: 'Mark as read',
                  onPressed: () async {
                    await ref.read(repoProvider).markAlertRead(alert.id);
                    ref.invalidate(alertsProvider);
                  },
                ),
              ),
      ),
    );
  }

  String _timeAgo(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 60) return '${d.inMinutes}m ago';
    if (d.inHours < 24) return '${d.inHours}h ago';
    return '${d.inDays}d ago';
  }
}
