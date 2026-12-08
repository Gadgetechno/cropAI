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
    _StepData(
      icon: Icons.document_scanner_outlined,
      tag: 'OFFLINE TFLITE AI',
      title: 'Instant Leaf Diagnosis',
      body: 'Capture a single tomato leaf in daylight. On-device AI assesses image quality and classifies conditions without needing mobile data.',
      highlights: ['No internet required', 'Quality & blur guard', 'Honest retake prompt'],
    ),
    _StepData(
      icon: Icons.thunderstorm_outlined,
      tag: 'EARLY RISK ALERTS',
      title: 'Weather-Driven Warnings',
      body: 'Live Open-Meteo forecasts evaluate humidity, rain, and temperature windows to warn you before blight spreads.',
      highlights: ['7-day forecast', 'Per-disease risk bars', '~11 km location privacy'],
    ),
    _StepData(
      icon: Icons.auto_awesome_outlined,
      tag: 'EVIDENCE-GROUNDED RAG',
      title: 'Trusted Agronomist Chat',
      body: 'Ask follow-up questions about symptoms, causes, treatment, and prevention—grounded in ICAR, FAO, CABI, and university guides.',
      highlights: ['Source citations', 'Follow-up context', 'Zero invented dosages'],
    ),
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _done() async {
    await ref.read(servicesProvider).prefs.setBool(prefOnboardingDone, true);
    if (mounted) context.go('/login');
  }

  @override
  Widget build(BuildContext context) {
    final step = _pages[_page];
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: AppGradients.heroNavy),
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                      decoration: BoxDecoration(
                        color: AppColors.white.withAlpha(20),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        'Step ${_page + 1} of ${_pages.length}',
                        style: const TextStyle(color: AppColors.neonLime, fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: _done,
                      child: const Text('Skip', style: TextStyle(color: Color(0xFFCBD5E1))),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: PageView.builder(
                  controller: _controller,
                  itemCount: _pages.length,
                  onPageChanged: (i) => setState(() => _page = i),
                  itemBuilder: (_, i) => _StepView(data: _pages[i]),
                ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 28),
                decoration: BoxDecoration(
                  color: Theme.of(context).scaffoldBackgroundColor,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(
                        _pages.length,
                        (i) => AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          width: _page == i ? 28 : 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: _page == i ? AppColors.green : AppColors.neutral.withAlpha(80),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      alignment: WrapAlignment.center,
                      children: [
                        for (final h in step.highlights)
                          Chip(
                            label: Text(h, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                            backgroundColor: AppColors.greenSoft,
                            labelStyle: const TextStyle(color: AppColors.forest),
                            side: BorderSide.none,
                          ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      onPressed: () {
                        if (_page < _pages.length - 1) {
                          _controller.nextPage(duration: const Duration(milliseconds: 280), curve: Curves.easeOut);
                        } else {
                          _done();
                        }
                      },
                      icon: Icon(_page < _pages.length - 1 ? Icons.arrow_forward : Icons.check_circle_outline),
                      label: Text(_page < _pages.length - 1 ? 'Continue' : 'Get Started'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StepView extends StatelessWidget {
  const _StepView({required this.data});
  final _StepData data;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.white.withAlpha(15),
              border: Border.all(color: AppColors.cyan.withAlpha(140), width: 2),
              boxShadow: [BoxShadow(color: AppColors.cyan.withAlpha(45), blurRadius: 24)],
            ),
            child: Icon(data.icon, size: 64, color: AppColors.neonLime),
          ),
          const SizedBox(height: 28),
          Text(
            data.tag,
            style: const TextStyle(color: AppColors.cyan, fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 1.4),
          ),
          const SizedBox(height: 10),
          Text(
            data.title,
            style: const TextStyle(color: AppColors.white, fontSize: 25, fontWeight: FontWeight.w800),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 14),
          Text(
            data.body,
            style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 15, height: 1.45),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _StepData {
  const _StepData({
    required this.icon,
    required this.tag,
    required this.title,
    required this.body,
    required this.highlights,
  });
  final IconData icon;
  final String tag;
  final String title;
  final String body;
  final List<String> highlights;
}
