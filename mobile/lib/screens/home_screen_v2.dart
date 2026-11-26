import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../app/providers.dart';
import '../app/services.dart';
import '../app/session.dart';
import '../core/strings.dart';
import '../core/theme.dart';

/// Simplified Home Screen v2 - Fixes rendering issues
class HomeScreenV2 extends ConsumerWidget {
  const HomeScreenV2({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    final services = ref.watch(servicesProvider);

    // Not signed in - show prompt
    if (!session.signedIn) {
      return Scaffold(
        appBar: _buildAppBar(),
        body: Center(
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
        ),
      );
    }

    // Signed in - show dashboard
    return Scaffold(
      appBar: _buildAppBar(),
      body: SingleChildScrollView(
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
              'AI-powered disease detection for your crops',
              style: TextStyle(color: AppColors.neutral, fontSize: 14),
            ),
            const SizedBox(height: 20),

            // Model status
            if (!services.classifier.available)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.riskModerate.withAlpha(20),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.riskModerate.withAlpha(60)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.warning_amber, color: AppColors.riskModerate, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        services.classifier.unavailableReason ?? 'ML model not available',
                        style: TextStyle(color: AppColors.riskModerate, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
            if (!services.classifier.available) const SizedBox(height: 16),

            // Main Scan Button
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: services.classifier.available ? () => context.push('/detect') : null,
                icon: const Icon(Icons.camera_alt, size: 24),
                label: const Text(
                  'Scan a Leaf',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                ),
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(60)),
              ),
            ),
            const SizedBox(height: 24),

            // Quick Actions
            Row(
              children: [
                Expanded(
                  child: _QuickActionButton(
                    icon: Icons.cloud,
                    label: 'Weather',
                    onTap: () => context.go('/weather'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _QuickActionButton(
                    icon: Icons.history,
                    label: 'History',
                    onTap: () => context.go('/history'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Info Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.greenSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppColors.green.withAlpha(30),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(Icons.info_outline, color: AppColors.green, size: 20),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        'How to Use',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: AppColors.green,
                            ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '1. Take a photo of a leaf\n2. Let AI analyze it\n3. Get instant diagnosis\n4. Follow recommendations',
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

            // Settings button
            OutlinedButton.icon(
              onPressed: () => context.push('/settings'),
              icon: const Icon(Icons.settings),
              label: const Text('Go to Settings'),
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            ),
            const SizedBox(height: 16),

            // Disclaimer
            Text(
              S.disclaimer,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.neutral),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar() {
    return AppBar(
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
      surfaceTintColor: Colors.transparent,
      elevation: 0,
    );
  }
}

class _QuickActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _QuickActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: AppColors.greenSoft, width: 1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Icon(icon, size: 28, color: AppColors.green),
            const SizedBox(height: 8),
            Text(
              label,
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
