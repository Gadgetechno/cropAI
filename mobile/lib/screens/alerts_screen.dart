import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../app/providers.dart';
import '../app/session.dart';
import '../core/strings.dart';
import '../core/theme.dart';
import '../data/models.dart';

class AlertsScreen extends ConsumerStatefulWidget {
  const AlertsScreen({super.key});

  @override
  ConsumerState<AlertsScreen> createState() => _AlertsScreenState();
}

class _AlertsScreenState extends ConsumerState<AlertsScreen> {
  bool _unreadOnly = false;

  Future<void> _markRead(AlertItem alert) async {
    try {
      await ref.read(repoProvider).markAlertRead(alert.id);
      ref.invalidate(alertsProvider);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not update alert: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final muted = isDark ? const Color(0xFF94A3B8) : AppColors.neutral;

    if (!session.signedIn) {
      return Scaffold(
        appBar: AppBar(title: const Text('Early Warning Alerts')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.notifications_off_outlined, size: 48, color: AppColors.riskModerate),
                    const SizedBox(height: 12),
                    const Text('Sign in for Field Alerts', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 6),
                    Text('Sign in to receive weather-triggered early warnings for your farms.',
                        textAlign: TextAlign.center, style: TextStyle(color: muted)),
                    const SizedBox(height: 16),
                    FilledButton(onPressed: () => context.go('/login'), child: const Text('Sign In')),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    final alertsAsync = ref.watch(alertsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Early Warning Alerts'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => ref.invalidate(alertsProvider),
          ),
        ],
      ),
      body: alertsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.cloud_off, size: 46, color: AppColors.riskHigh),
                const SizedBox(height: 10),
                Text('Could not load alerts: $e', textAlign: TextAlign.center),
                const SizedBox(height: 12),
                OutlinedButton(onPressed: () => ref.invalidate(alertsProvider), child: const Text('Retry')),
              ],
            ),
          ),
        ),
        data: (cached) {
          final all = cached.data;
          final unreadCount = all.where((a) => !a.isRead).length;
          final items = _unreadOnly ? all.where((a) => !a.isRead).toList() : all;

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                child: SegmentedButton<bool>(
                  segments: [
                    ButtonSegment(value: false, label: Text('All (${all.length})')),
                    ButtonSegment(value: true, label: Text('Unread ($unreadCount)')),
                  ],
                  selected: {_unreadOnly},
                  onSelectionChanged: (s) => setState(() => _unreadOnly = s.first),
                ),
              ),
              if (cached.fromCache)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.cyan.withAlpha(24),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.offline_bolt, size: 18, color: Color(0xFF0284C7)),
                        SizedBox(width: 8),
                        Expanded(child: Text('Showing cached alerts (offline).', style: TextStyle(fontSize: 12.5))),
                      ],
                    ),
                  ),
                ),
              Expanded(
                child: items.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.notifications_none, size: 52, color: muted),
                            const SizedBox(height: 10),
                            Text(
                              _unreadOnly ? 'All alerts are read.' : 'No early-warning alerts yet.',
                              style: TextStyle(fontSize: 15, color: muted),
                            ),
                          ],
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: () async => ref.invalidate(alertsProvider),
                        child: ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                          itemCount: items.length,
                          itemBuilder: (_, i) {
                            final a = items[i];
                            final color = _severityColor(a.severity);
                            return Card(
                              margin: const EdgeInsets.only(bottom: 10),
                              clipBehavior: Clip.antiAlias,
                              child: Container(
                                decoration: BoxDecoration(
                                  border: Border(left: BorderSide(color: color, width: 4.5)),
                                ),
                                padding: const EdgeInsets.all(15),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: color.withAlpha(26),
                                            borderRadius: BorderRadius.circular(10),
                                          ),
                                          child: Text(
                                            a.severity.toUpperCase(),
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w800,
                                              color: color,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        if (!a.isRead)
                                          Container(
                                            width: 8,
                                            height: 8,
                                            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                                          ),
                                        const Spacer(),
                                        Text(
                                          a.createdAt.toLocal().toString().substring(0, 16),
                                          style: TextStyle(fontSize: 11.5, color: muted),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      S.alertMessage(a.messageKey, a.params),
                                      style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, height: 1.35),
                                    ),
                                    const SizedBox(height: 10),
                                    Row(
                                      children: [
                                        TextButton.icon(
                                          onPressed: () => context.go('/weather'),
                                          icon: const Icon(Icons.wb_sunny_outlined, size: 17),
                                          label: const Text('Weather Risk'),
                                        ),
                                        const Spacer(),
                                        if (!a.isRead)
                                          OutlinedButton(
                                            style: OutlinedButton.styleFrom(
                                              minimumSize: const Size(0, 36),
                                              padding: const EdgeInsets.symmetric(horizontal: 14),
                                            ),
                                            onPressed: () => _markRead(a),
                                            child: const Text('Acknowledge'),
                                          )
                                        else
                                          Text('Read', style: TextStyle(fontSize: 12, color: muted)),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  static Color _severityColor(String sev) => switch (sev) {
        'high' => AppColors.riskHigh,
        'moderate' => AppColors.riskModerate,
        _ => AppColors.green,
      };
}
