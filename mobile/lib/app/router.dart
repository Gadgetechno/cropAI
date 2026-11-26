import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../screens/alerts_screen.dart';
import '../screens/detection_screen.dart';
import '../screens/history_screen.dart';
import '../screens/home_screen.dart';
import '../screens/login_screen.dart';
import '../screens/model_selection_screen.dart';
import '../screens/onboarding_screen.dart';
import '../screens/profile_screen.dart';
import '../screens/result_screen.dart';
import '../screens/settings_screen.dart';
import '../screens/splash_screen.dart';
import '../screens/weather_screen.dart';
import 'services.dart';
import 'session.dart';

final _shellKey = GlobalKey<NavigatorState>();

final routerProvider = Provider<GoRouter>((ref) {
  final session = ref.watch(sessionProvider);
  final bootstrap = ref.watch(bootstrapProvider);

  return GoRouter(
    navigatorKey: _shellKey,
    initialLocation: '/splash',
    redirect: (context, state) {
      final loading = bootstrap.isLoading;
      final at = state.matchedLocation;

      // Always show splash while loading
      if (loading) {
        if (at != '/splash') return '/splash';
        return null;
      }
      
      // Loading done - redirect from splash
      if (at == '/splash') {
        final services = bootstrap.requireValue;
        final onboarded = services.prefs.getBool('onboarding_done') ?? false;
        final guestMode = services.prefs.getBool('guest_mode') ?? false;
        
        // First time: show onboarding
        if (!onboarded) return '/onboarding';
        
        // Not signed in and not guest: show login
        if (!session.signedIn && !guestMode) return '/login';
        
        // Otherwise go to home
        return '/';
      }
      
      // If trying to access protected routes without auth
      final services = bootstrap.valueOrNull;
      if (services != null) {
        final guestMode = services.prefs.getBool('guest_mode') ?? false;
        if (!session.signedIn && !guestMode) {
          if (at != '/login' && at != '/onboarding' && at != '/splash') {
            return '/login';
          }
        }
      }
      
      return null;
    },
    routes: [
      GoRoute(path: '/splash', builder: (_, __) => const SplashScreen()),
      GoRoute(path: '/onboarding', builder: (_, __) => const OnboardingScreen()),
      GoRoute(path: '/login', builder: (_, __) => const LoginScreen()),
      ShellRoute(
        builder: (context, state, child) => _Shell(child: child),
        routes: [
          GoRoute(path: '/', builder: (_, __) => const HomeScreen()),
          GoRoute(path: '/weather', builder: (_, __) => const WeatherScreen()),
          GoRoute(path: '/history', builder: (_, __) => const HistoryScreen()),
          GoRoute(path: '/profile', builder: (_, __) => const ProfileScreen()),
        ],
      ),
      GoRoute(path: '/detect', builder: (_, __) => const DetectionScreen()),
      GoRoute(
        path: '/result/:id',
        builder: (_, state) => ResultScreen(scanId: state.pathParameters['id']!),
      ),
      GoRoute(path: '/alerts', builder: (_, __) => const AlertsScreen()),
      GoRoute(path: '/settings', builder: (_, __) => const SettingsScreen()),
      GoRoute(path: '/models', builder: (_, __) => const ModelSelectionScreen()),
    ],
  );
});

class _Shell extends StatelessWidget {
  const _Shell({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).matchedLocation;
    final index = switch (location) {
      '/weather' => 1,
      '/history' => 2,
      '/profile' => 3,
      _ => 0,
    };
    return Scaffold(
      body: child,
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (i) {
          final path = switch (i) { 1 => '/weather', 2 => '/history', 3 => '/profile', _ => '/' };
          context.go(path);
        },
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.cloud_outlined), selectedIcon: Icon(Icons.cloud), label: 'Weather'),
          NavigationDestination(icon: Icon(Icons.history), selectedIcon: Icon(Icons.history), label: 'History'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Profile'),
        ],
      ),
    );
  }
}
