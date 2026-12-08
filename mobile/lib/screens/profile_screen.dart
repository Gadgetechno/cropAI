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
    final scansCount = ref.watch(scansProvider).valueOrNull?.length ?? 0;
    final farmsCount = ref.watch(farmsProvider).valueOrNull?.data.length ?? 0;
    final alertsCount = ref.watch(alertsProvider).valueOrNull?.data.where((a) => !a.isRead).length ?? 0;

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Container(
              padding: const EdgeInsets.fromLTRB(20, 48, 20, 28),
              decoration: const BoxDecoration(
                gradient: AppGradients.heroNavy,
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(30)),
              ),
              child: SafeArea(
                bottom: false,
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Profile', style: TextStyle(color: AppColors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                        IconButton(
                          icon: const Icon(Icons.settings_outlined, color: AppColors.white),
                          onPressed: () => context.push('/settings'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    if (!session.signedIn) ...[
                      const CircleAvatar(
                        radius: 36,
                        backgroundColor: Color(0xFF1E3A5F),
                        child: Icon(Icons.person_outline, size: 38, color: AppColors.cyan),
                      ),
                      const SizedBox(height: 12),
                      const Text('Offline Guest Mode', style: TextStyle(color: AppColors.white, fontSize: 19, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 4),
                      const Text('Sign in to sync scans, farms, and live alerts', style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 13)),
                    ] else
                      profileAsync.when(
                        loading: () => const Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator(color: AppColors.neonLime)),
                        error: (_, __) => const Text('Profile unavailable offline', style: TextStyle(color: AppColors.white)),
                        data: (cached) {
                          final p = cached?.data;
                          final initial = (p != null && p.displayName.isNotEmpty) ? p.displayName[0].toUpperCase() : '?';
                          return Column(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(3),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(color: AppColors.neonLime, width: 2),
                                ),
                                child: CircleAvatar(
                                  radius: 36,
                                  backgroundColor: AppColors.green,
                                  child: Text(initial, style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: AppColors.white)),
                                ),
                              ),
                              const SizedBox(height: 12),
                              Text(p?.displayName ?? 'Farmer', style: const TextStyle(color: AppColors.white, fontSize: 20, fontWeight: FontWeight.w800)),
                              if (p?.email != null) Text(p!.email!, style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 13)),
                            ],
                          );
                        },
                      ),
                  ],
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.all(16),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                // 3-column KPI Bento Row
                Row(
                  children: [
                    Expanded(child: _KpiTile('$scansCount', 'Scans', Icons.document_scanner_outlined)),
                    const SizedBox(width: 10),
                    Expanded(child: _KpiTile('$farmsCount', 'Farms', Icons.agriculture)),
                    const SizedBox(width: 10),
                    Expanded(child: _KpiTile('$alertsCount', 'Unread', Icons.notifications_active_outlined)),
                  ],
                ),
                const SizedBox(height: 16),

                Card(
                  child: Column(
                    children: [
                      if (session.signedIn) ...[
                        ListTile(
                          leading: const Icon(Icons.agriculture, color: AppColors.green),
                          title: const Text('Manage Farms', style: TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: const Text('Add plots, locations, and crops'),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => context.push('/farms'),
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(Icons.notifications_outlined, color: AppColors.green),
                          title: const Text('Early Warning Alerts', style: TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: const Text('Review disease risk warnings'),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => context.push('/alerts'),
                        ),
                        const Divider(height: 1),
                      ],
                      ListTile(
                        leading: const Icon(Icons.history, color: AppColors.green),
                        title: const Text('Diagnosis History', style: TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: const Text('View all offline & synced scans'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => context.go('/history'),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.tune, color: AppColors.green),
                        title: const Text('App Settings & Theme', style: TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: const Text('Light/Dark mode, model parity, sync'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => context.push('/settings'),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 18),
                if (session.signedIn)
                  OutlinedButton.icon(
                    onPressed: () async {
                      await ref.read(sessionProvider.notifier).signOut();
                      if (context.mounted) context.go('/login');
                    },
                    icon: const Icon(Icons.logout, color: AppColors.riskHigh),
                    label: const Text('Sign Out', style: TextStyle(color: AppColors.riskHigh)),
                  )
                else
                  FilledButton.icon(
                    onPressed: () => context.go('/login'),
                    icon: const Icon(Icons.login),
                    label: const Text('Sign In or Register'),
                  ),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}

class _KpiTile extends StatelessWidget {
  const _KpiTile(this.value, this.label, this.icon);
  final String value;
  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        child: Column(
          children: [
            Icon(icon, color: AppColors.green, size: 22),
            const SizedBox(height: 6),
            Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            Text(label, style: const TextStyle(fontSize: 12, color: AppColors.neutral)),
          ],
        ),
      ),
    );
  }
}
