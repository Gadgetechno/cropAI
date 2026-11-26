import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../app/providers.dart';
import '../app/services.dart';
import '../app/session.dart';
import '../core/strings.dart';
import '../core/theme.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    final services = ref.watch(servicesProvider);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.greenSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.eco, size: 22, color: AppColors.green),
            ),
            const SizedBox(width: 12),
            const Text(
              'CropCare AI',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 20),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.tune),
            tooltip: 'Select Model',
            onPressed: () => context.push('/models'),
          ),
          if (session.signedIn)
            IconButton(
              icon: const Icon(Icons.settings),
              onPressed: () => context.push('/settings'),
            ),
        ],
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      body: session.signedIn ? _buildSignedIn(context, ref, services) : _buildNotSignedIn(context, ref),
    );
  }

  Widget _buildNotSignedIn(BuildContext context, WidgetRef ref) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.lock_outline, size: 64, color: AppColors.neutral),
            const SizedBox(height: 20),
            Text('Sign In Required',
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            Text('Sign in to access weather, farms, and cloud sync',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.neutral, fontSize: 14)),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () => context.go('/login'),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              child: const Text('Sign In / Sign Up'),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () => ref.read(sessionProvider.notifier).continueAsGuest(),
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              child: const Text('Continue as Guest'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSignedIn(BuildContext context, WidgetRef ref, AppServices services) {
    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(farmsProvider);
        ref.invalidate(alertsProvider);
        ref.invalidate(scansProvider);
      },
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Greeting
            Text(
              'Welcome, Farmer 🌾',
              style: Theme.of(context)
                  .textTheme
                  .headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              'AI-powered disease detection',
              style: TextStyle(color: AppColors.neutral, fontSize: 14),
            ),
            const SizedBox(height: 20),

            // Scan button
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed:
                    services.classifier.available ? () => context.push('/detect') : null,
                icon: const Icon(Icons.camera_alt, size: 24),
                label: const Text(
                  'Scan a Leaf',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                ),
                style:
                    FilledButton.styleFrom(minimumSize: const Size.fromHeight(60)),
              ),
            ),
            const SizedBox(height: 20),

            // Quick actions
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => context.go('/weather'),
                    icon: const Icon(Icons.cloud),
                    label: const Text('Weather'),
                    style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => context.go('/history'),
                    icon: const Icon(Icons.history),
                    label: const Text('History'),
                    style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Settings button
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => context.push('/settings'),
                icon: const Icon(Icons.settings),
                label: const Text('Settings & Farms'),
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              ),
            ),
            const SizedBox(height: 20),

            // Info card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.greenSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'How to Use',
                    style: Theme.of(context)
                        .textTheme
                        .titleSmall
                        ?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.green,
                        ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '1. Take a photo of a leaf\n2. Tap "Scan"\n3. Get instant diagnosis\n4. Follow recommendations',
                    style: TextStyle(
                      color: AppColors.green.withAlpha(200),
                      fontSize: 13,
                      height: 1.6,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Disclaimer
            Text(
              S.disclaimer,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: AppColors.neutral),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
