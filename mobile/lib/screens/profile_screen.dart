import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../app/providers.dart';
import '../app/session.dart';
import '../core/theme.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    final profileAsync = ref.watch(profileProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile'),
        actions: [
          IconButton(icon: const Icon(Icons.settings), onPressed: () => context.push('/settings')),
        ],
      ),
      body: !session.signedIn
          ? _SignedOut(ref: ref)
          : profileAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('Could not load profile')),
              data: (cached) {
                if (cached == null) return _SignedOut(ref: ref);
                final profile = cached.data;
                return RefreshIndicator(
                  onRefresh: () async => ref.invalidate(profileProvider),
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Center(
                        child: Column(
                          children: [
                            CircleAvatar(
                              radius: 40,
                              backgroundColor: AppColors.greenSoft,
                              child: Text(
                                profile.displayName.isNotEmpty ? profile.displayName[0].toUpperCase() : '?',
                                style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: AppColors.green),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(profile.displayName,
                                style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
                            if (profile.email != null)
                              Text(profile.email!, style: TextStyle(color: AppColors.neutral)),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),

                      // Stats
                      _StatsRow(ref: ref),

                      const SizedBox(height: 20),

                      Card(
                        child: Column(
                          children: [
                            _SettingsTile(
                              icon: Icons.notifications_outlined,
                              title: 'Notifications',
                              trailing: Text(profile.notificationsEnabled ? 'On' : 'Off',
                                  style: TextStyle(color: AppColors.neutral)),
                              onTap: () => context.push('/settings'),
                            ),
                            const Divider(height: 1),
                            _SettingsTile(
                              icon: Icons.warning_amber,
                              title: 'Min Alert Severity',
                              trailing: Text(profile.minAlertSeverity,
                                  style: TextStyle(color: AppColors.neutral)),
                              onTap: () => context.push('/settings'),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 20),

                      OutlinedButton.icon(
                        onPressed: () async {
                          await ref.read(sessionProvider.notifier).signOut();
                          if (context.mounted) context.go('/login');
                        },
                        icon: const Icon(Icons.logout, color: AppColors.riskHigh),
                        label: const Text('Sign Out', style: TextStyle(color: AppColors.riskHigh)),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}

class _SignedOut extends StatelessWidget {
  const _SignedOut({required this.ref});
  final WidgetRef ref;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.person_outline, size: 64, color: AppColors.neutral.withAlpha(100)),
            const SizedBox(height: 16),
            Text('Sign in to sync your scans and get weather alerts.',
                textAlign: TextAlign.center, style: TextStyle(color: AppColors.neutral)),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () => context.go('/login'),
              child: const Text('Sign In'),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatsRow extends StatelessWidget {
  const _StatsRow({required this.ref});
  final WidgetRef ref;

  @override
  Widget build(BuildContext context) {
    final scansCount = ref.watch(scansProvider).valueOrNull?.length ?? 0;
    final pendingCount = ref.watch(pendingSyncCountProvider).valueOrNull ?? 0;
    final alertsCount = ref.watch(alertsProvider).valueOrNull?.data.length ?? 0;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        _StatItem('$scansCount', 'Scans'),
        _StatItem('$pendingCount', 'Pending'),
        _StatItem('$alertsCount', 'Alerts'),
      ],
    );
  }
}

class _StatItem extends StatelessWidget {
  const _StatItem(this.value, this.label);
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(value, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: AppColors.green)),
        Text(label, style: TextStyle(fontSize: 13, color: AppColors.neutral)),
      ],
    );
  }
}

class _SettingsTile extends StatelessWidget {
  const _SettingsTile({required this.icon, required this.title, this.trailing, this.onTap});
  final IconData icon;
  final String title;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, color: AppColors.green),
      title: Text(title),
      trailing: trailing ?? const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }
}
