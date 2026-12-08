import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:go_router/go_router.dart';

import '../app/providers.dart';
import '../app/services.dart';
import '../app/session.dart';
import '../core/theme.dart';
import '../data/api_client.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  String? _parityStatus;
  bool _checkingParity = false;

  Future<void> _runParityCheck() async {
    final services = ref.read(servicesProvider);
    if (!services.classifier.available) {
      setState(() => _parityStatus = 'Model unavailable.');
      return;
    }
    setState(() { _checkingParity = true; _parityStatus = null; });
    try {
      final raw = await rootBundle.loadString('assets/models/parity/expected.json');
      final json = jsonDecode(raw) as Map<String, dynamic>;
      final tol = (json['tolerance'] as num).toDouble();
      final images = (json['images'] as List).cast<Map<String, dynamic>>();
      var maxDiff = 0.0;
      var matches = 0;
      for (final item in images) {
        final bytes = (await rootBundle.load('assets/models/parity/${item['file']}')).buffer.asUint8List();
        final got = await services.classifier.rawProbabilities(bytes);
        final exp = [for (final v in item['probs'] as List) (v as num).toDouble()];
        var topGot = 0, topExp = 0;
        for (var i = 0; i < got.length; i++) {
          if (got[i] > got[topGot]) topGot = i;
          if (exp[i] > exp[topExp]) topExp = i;
          final d = (got[i] - exp[i]).abs();
          if (d > maxDiff) maxDiff = d;
        }
        if (topGot == topExp) matches++;
      }
      setState(() => _parityStatus =
          'Checked ${images.length} images: $matches/${images.length} top-1 match, max Δ=${maxDiff.toStringAsFixed(4)} (tol $tol)');
    } catch (e) {
      setState(() => _parityStatus = 'Parity bundle not found or error: $e');
    } finally {
      if (mounted) setState(() => _checkingParity = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final services = ref.watch(servicesProvider);
    final farmsAsync = ref.watch(farmsProvider);
    final profileAsync = ref.watch(profileProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Model info
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.memory, color: AppColors.green, size: 20),
                      const SizedBox(width: 8),
                      Text('ML Model',
                          style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text('Version: ${services.classifier.meta.modelVersion}'),
                  Text('Crop: ${services.labels.displayName}'),
                  Text('Classes: ${services.labels.codes.length}'),
                  Text('Status: ${services.classifier.available ? "Ready" : services.classifier.unavailableReason ?? "Unavailable"}'),
                  if (services.classifier.available) ...[
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: _checkingParity ? null : _runParityCheck,
                      icon: const Icon(Icons.verified_outlined, size: 18),
                      label: Text(_checkingParity ? 'Checking...' : 'Verify On-Device Model'),
                    ),
                    if (_parityStatus != null) ...[
                      const SizedBox(height: 6),
                      Text(_parityStatus!, style: const TextStyle(fontSize: 12)),
                    ],
                  ],
                ],
              ),
            ),
          ),

          const SizedBox(height: 12),

          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const Icon(Icons.brightness_6_outlined, color: AppColors.green, size: 20),
                  const SizedBox(width: 10),
                  const Expanded(child: Text('Theme', style: TextStyle(fontWeight: FontWeight.w600))),
                  DropdownButton<ThemeMode>(
                    value: ref.watch(themeModeProvider),
                    items: const [
                      DropdownMenuItem(value: ThemeMode.system, child: Text('System')),
                      DropdownMenuItem(value: ThemeMode.light, child: Text('Light')),
                      DropdownMenuItem(value: ThemeMode.dark, child: Text('Dark')),
                    ],
                    onChanged: (m) {
                      if (m != null) ref.read(themeModeProvider.notifier).setMode(m);
                    },
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 12),

          if (session.signedIn) ...[
            profileAsync.when(
              loading: () => const SizedBox.shrink(),
              error: (_, __) => const SizedBox.shrink(),
              data: (cached) {
                final profile = cached?.data;
                if (profile == null) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.notifications_active_outlined, color: AppColors.green, size: 20),
                              const SizedBox(width: 8),
                              Text('Notifications',
                                  style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
                            ],
                          ),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Early warning alerts'),
                            value: profile.notificationsEnabled,
                            onChanged: (v) async {
                              await ref.read(repoProvider).updateProfile({'notifications_enabled': v});
                              ref.invalidate(profileProvider);
                            },
                          ),
                          Row(
                            children: [
                              const Expanded(child: Text('Minimum alert severity')),
                              DropdownButton<String>(
                                value: profile.minAlertSeverity,
                                items: const [
                                  DropdownMenuItem(value: 'low', child: Text('Low')),
                                  DropdownMenuItem(value: 'moderate', child: Text('Moderate')),
                                  DropdownMenuItem(value: 'high', child: Text('High')),
                                ],
                                onChanged: (v) async {
                                  if (v == null) return;
                                  await ref.read(repoProvider).updateProfile({'min_alert_severity': v});
                                  ref.invalidate(profileProvider);
                                },
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ],

          // Farms
          if (session.signedIn) ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.location_on, color: AppColors.green, size: 20),
                        const SizedBox(width: 8),
                        Text('Farms',
                            style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
                        const Spacer(),
                        IconButton(
                          icon: const Icon(Icons.add),
                          onPressed: () => _showAddFarmDialog(context),
                        ),
                      ],
                    ),
                    farmsAsync.when(
                      loading: () => const Padding(
                          padding: EdgeInsets.all(12), child: Center(child: CircularProgressIndicator())),
                      error: (e, _) => Text('$e', style: TextStyle(color: AppColors.riskHigh)),
                      data: (cached) {
                        final farms = cached.data;
                        if (farms.isEmpty) {
                          return const Padding(
                            padding: EdgeInsets.symmetric(vertical: 8),
                            child: Text('No farms added. Add a farm to get location-based weather.'),
                          );
                        }
                        return Column(
                          children: farms
                              .map((f) => ListTile(
                                    leading: const Icon(Icons.grass, color: AppColors.green),
                                    title: Text(f.name),
                                    subtitle: Text('${f.coarseLocation ?? ""} (${f.latitude.toStringAsFixed(1)}, ${f.longitude.toStringAsFixed(1)})'),
                                    trailing: IconButton(
                                      icon: const Icon(Icons.delete_outline, size: 20),
                                      onPressed: () => _deleteFarm(f.id, f.name),
                                    ),
                                    onTap: () {
                                      ref.read(selectedFarmIdProvider.notifier).select(f.id);
                                      ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(content: Text('Selected ${f.name}')));
                                    },
                                  ))
                              .toList(),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 12),

            // Sync status
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.sync, color: AppColors.green, size: 20),
                        const SizedBox(width: 8),
                        Text('Sync',
                            style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(services.sync.last?.describe() ?? 'Not synced yet'),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: () async {
                        await services.sync.syncNow();
                        ref.invalidate(pendingSyncCountProvider);
                        if (mounted) setState(() {});
                      },
                      child: const Text('Sync Now'),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 12),

            // Account actions
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.logout, color: AppColors.riskModerate),
                    title: const Text('Sign Out'),
                    onTap: () async {
                      await ref.read(sessionProvider.notifier).signOut();
                      if (mounted) context.go('/login');
                    },
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: Icon(Icons.delete_forever, color: AppColors.riskHigh),
                    title: Text('Delete Account', style: TextStyle(color: AppColors.riskHigh)),
                    onTap: () => _confirmDelete(context),
                  ),
                ],
              ),
            ),
          ] else ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Text('Sign in to sync scans and manage farms'),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: () => context.go('/login'),
                      child: const Text('Sign In'),
                    ),
                  ],
                ),
              ),
            ),
          ],

          const SizedBox(height: 24),
          Center(
            child: Text('CropCare AI v0.1.0',
                style: TextStyle(color: AppColors.neutral, fontSize: 12)),
          ),
        ],
      ),
    );
  }

  void _showAddFarmDialog(BuildContext context) {
    final nameC = TextEditingController();
    final latC = TextEditingController();
    final lonC = TextEditingController();
    final locationC = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Farm'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: nameC, decoration: const InputDecoration(labelText: 'Farm Name', border: OutlineInputBorder())),
              const SizedBox(height: 12),
              TextField(controller: latC, decoration: const InputDecoration(labelText: 'Latitude', border: OutlineInputBorder()),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true)),
              const SizedBox(height: 12),
              TextField(controller: lonC, decoration: const InputDecoration(labelText: 'Longitude', border: OutlineInputBorder()),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true)),
              const SizedBox(height: 12),
              TextField(controller: locationC, decoration: const InputDecoration(labelText: 'Location (optional)', border: OutlineInputBorder())),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              final lat = double.tryParse(latC.text);
              final lon = double.tryParse(lonC.text);
              if (nameC.text.trim().isEmpty || lat == null || lon == null) {
                ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Please fill in name, latitude, and longitude')));
                return;
              }
              Navigator.pop(ctx);
              try {
                final tz = await FlutterTimezone.getLocalTimezone();
                await ref.read(repoProvider).createFarm(
                  name: nameC.text.trim(),
                  latitude: lat,
                  longitude: lon,
                  timezone: tz,
                  coarseLocation: locationC.text.trim().isEmpty ? null : locationC.text.trim(),
                  cropCode: 'tomato',
                );
                ref.invalidate(farmsProvider);
              } on ApiException catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
                }
              }
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }

  void _deleteFarm(String id, String name) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Farm?'),
        content: Text('Remove "$name"? Weather history for this farm will be lost.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await ref.read(repoProvider).deleteFarm(id);
              ref.invalidate(farmsProvider);
            },
            child: Text('Delete', style: TextStyle(color: AppColors.riskHigh)),
          ),
        ],
      ),
    );
  }

  void _confirmDelete(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Account?'),
        content: const Text(
            'This will permanently delete your account, farms, detection history, and alerts. This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                await ref.read(repoProvider).deleteAccount();
                await ref.read(sessionProvider.notifier).signOut(deleteLocalData: true);
                if (mounted) context.go('/login');
              } on ApiException catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
                }
              }
            },
            child: Text('Delete Forever', style: TextStyle(color: AppColors.riskHigh)),
          ),
        ],
      ),
    );
  }
}
