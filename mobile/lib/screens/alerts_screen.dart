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
      appBar: AppBar(title: const Text('Early Warning Alerts')),
      body: alertsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline, size: 48, color: AppColors.riskHigh),
              const SizedBox(height: 12),
              Text('Could not load alerts', style: TextStyle(color: AppColors.neutral)),
              Text('$e', style: TextStyle(fontSize: 12, color: AppColors.neutral)),
            ],
          ),
        ),
        data: (cached) {
          final alerts = cached.data;
          if (alerts.isEmpty) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.notifications_none, size: 64, color: AppColors.neutral.withAlpha(100)),
                  const SizedBox(height: 12),
                  Text('No alerts yet', style: TextStyle(color: AppColors.neutral, fontSize: 16)),
                  const SizedBox(height: 8),
                  Text('Weather-based disease risk alerts will appear here.',
                      style: TextStyle(color: AppColors.neutral, fontSize: 13),
                      textAlign: TextAlign.center),
                ],
              ),
            );
          }
          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(alertsProvider),
            child: ListView.builder(
              padding: const EdgeInsets.all(12),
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
      color: isRead ? null : color.withAlpha(10),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: color.withAlpha(25),
          child: Icon(
            severity == 'high' ? Icons.warning : Icons.info_outline,
            color: color,
          ),
        ),
        title: Text(message, maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: color.withAlpha(25),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(S.riskLevel(severity),
                  style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600)),
            ),
            const SizedBox(width: 8),
            Text(_timeAgo(alert.createdAt),
                style: TextStyle(fontSize: 12, color: AppColors.neutral)),
          ],
        ),
        trailing: isRead
            ? null
            : IconButton(
                icon: const Icon(Icons.done, size: 20),
                tooltip: 'Mark as read',
                onPressed: () async {
                  await ref.read(repoProvider).markAlertRead(alert.id);
                  ref.invalidate(alertsProvider);
                },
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
