import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../app/providers.dart';
import '../app/services.dart';
import '../core/config.dart';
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
      body: 'Take a photo of your crop leaf and get an instant AI-powered disease diagnosis — works offline.',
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
    _PageData(
      icon: Icons.agriculture_outlined,
      title: 'Multiple Crops',
      body: 'Scan and monitor tomato, potato, rice, and more with specialized AI models.',
    ),
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _done() async {
    final services = ref.read(servicesProvider);
    final cropCode = ref.read(selectedCropCodeProvider);
    await services.prefs.setBool(prefOnboardingDone, true);
    if (mounted) context.go('/login');
  }

  @override
  Widget build(BuildContext context) {
    final cropCode = ref.watch(selectedCropCodeProvider);
    
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: _pages.length,
                onPageChanged: (i) => setState(() => _page = i),
                itemBuilder: (_, i) {
                  if (i == _pages.length - 1) {
                    return _buildCropSelectionPage();
                  }
                  return _buildPage(_pages[i]);
                },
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

  Widget _buildCropSelectionPage() {
    final cropCode = ref.watch(selectedCropCodeProvider);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(color: AppColors.greenSoft, shape: BoxShape.circle),
            child: const Icon(Icons.agriculture_outlined, size: 64, color: AppColors.green),
          ),
          const SizedBox(height: 40),
          Text('Select Your Crop',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
              textAlign: TextAlign.center),
          const SizedBox(height: 16),
          Text('Choose which crop you want to monitor',
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: AppColors.neutral),
              textAlign: TextAlign.center),
          const SizedBox(height: 32),
          ...AppConfig.supportedCrops.map((crop) {
            final isSelected = crop == cropCode;
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: GestureDetector(
                onTap: () {
                  ref.read(selectedCropCodeProvider.notifier).select(crop);
                },
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: isSelected ? AppColors.green.withAlpha(20) : Colors.transparent,
                    border: Border.all(
                      color: isSelected ? AppColors.green : AppColors.greenSoft,
                      width: isSelected ? 2 : 1,
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.greenSoft,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(
                          _getCropIcon(crop),
                          size: 24,
                          color: AppColors.green,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Text(
                          AppConfig.cropDisplayNames[crop] ?? crop,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 16,
                          ),
                        ),
                      ),
                      if (isSelected)
                        const Icon(Icons.check_circle, color: AppColors.green, size: 24),
                    ],
                  ),
                ),
              ),
            );
          }),
        ],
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

  IconData _getCropIcon(String crop) => switch (crop) {
    'potato' => Icons.bug_report_outlined,
    'rice' => Icons.grain,
    _ => Icons.local_florist_outlined,
  };
}

class _PageData {
  const _PageData({required this.icon, required this.title, required this.body});
  final IconData icon;
  final String title;
  final String body;
}
