import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/services.dart';
import '../core/theme.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _pulse;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat(reverse: true);
    _pulse = Tween<double>(begin: 0.94, end: 1.06).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(bootstrapProvider);
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: AppGradients.heroNavy),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ScaleTransition(
                scale: _pulse,
                child: Container(
                  padding: const EdgeInsets.all(26),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.white.withAlpha(18),
                    border: Border.all(color: AppColors.neonLime.withAlpha(160), width: 2),
                    boxShadow: [
                      BoxShadow(color: AppColors.neonLime.withAlpha(55), blurRadius: 28, spreadRadius: 2),
                    ],
                  ),
                  child: const Icon(Icons.eco, size: 68, color: AppColors.neonLime),
                ),
              ),
              const SizedBox(height: 26),
              Text(
                'CropCare AI',
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      color: AppColors.white,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
              ),
              const SizedBox(height: 8),
              Text(
                'Evidence-Grounded Crop Intelligence',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.cyan),
              ),
              const SizedBox(height: 44),
              const SizedBox(
                width: 32,
                height: 32,
                child: CircularProgressIndicator(strokeWidth: 2.8, color: AppColors.neonLime),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
