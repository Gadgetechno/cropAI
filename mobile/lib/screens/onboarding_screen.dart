import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../app/services.dart';
import '../core/theme.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _controller = PageController();
  int _page = 0;

  static const _pages = [
    _PageData(
      icon: Icons.camera_alt_outlined,
      title: 'Scan Crop Leaves',
      body: 'Take a photo of a tomato leaf and get an instant AI-powered disease diagnosis — works offline.',
    ),
    _PageData(
      icon: Icons.cloud_outlined,
      title: 'Weather-Based Risk',
      body: 'Get early warnings when weather conditions favour crop diseases in your area.',
    ),
    _PageData(
      icon: Icons.notifications_active_outlined,
      title: 'Early Warnings',
      body: 'Receive alerts so you can take action before disease spreads.',
    ),
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _done() async {
    final services = ref.read(servicesProvider);
    await services.prefs.setBool(prefOnboardingDone, true);
    if (mounted) context.go('/login');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: _pages.length,
                onPageChanged: (i) => setState(() => _page = i),
                itemBuilder: (_, i) => _buildPage(_pages[i]),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: Row(
                children: [
                  Row(
                    children: List.generate(
                      _pages.length,
                      (i) => AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        width: _page == i ? 24 : 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: _page == i ? AppColors.green : AppColors.greenSoft,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (_page < _pages.length - 1)
                    TextButton(
                      onPressed: () => _controller.nextPage(
                          duration: const Duration(milliseconds: 300), curve: Curves.easeInOut),
                      child: const Text('Next'),
                    )
                  else
                    FilledButton(onPressed: _done, child: const Text('Get Started')),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: TextButton(onPressed: _done, child: const Text('Skip')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPage(_PageData data) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(color: AppColors.greenSoft, shape: BoxShape.circle),
            child: Icon(data.icon, size: 64, color: AppColors.green),
          ),
          const SizedBox(height: 40),
          Text(data.title,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
              textAlign: TextAlign.center),
          const SizedBox(height: 16),
          Text(data.body,
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: AppColors.neutral),
              textAlign: TextAlign.center),
        ],
      ),
    );
  }
}

class _PageData {
  const _PageData({required this.icon, required this.title, required this.body});
  final IconData icon;
  final String title;
  final String body;
}
