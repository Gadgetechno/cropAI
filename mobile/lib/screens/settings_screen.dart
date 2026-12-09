import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../app/providers.dart';
import '../app/services.dart';
import '../app/session.dart';
import '../core/config.dart';
import '../core/strings.dart';
import '../core/theme.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _savingNotifs = false;
  bool _syncing = false;
  bool _testingAi = false;
  String? _syncStatusMsg;
  String? _aiTestMsg;

  Future<void> _updateNotif({bool? enabled, String? minSeverity}) async {
    setState(() => _savingNotifs = true);
    try {
      await ref.read(repoProvider).updateProfile({
        if (enabled != null) 'notifications_enabled': enabled,
        if (minSeverity != null) 'min_alert_severity': minSeverity,
      });
      ref.invalidate(profileProvider);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save settings: $e')));
      }
    } finally {
      if (mounted) setState(() => _savingNotifs = false);
    }
  }

  Future<void> _syncNow() async {
    setState(() {
      _syncing = true;
      _syncStatusMsg = null;
    });
    final res = await ref.read(servicesProvider).sync.syncNow();
    ref.read(scansVersionProvider.notifier).state++;
    if (mounted) {
      setState(() {
        _syncing = false;
        _syncStatusMsg = res.describe();
      });
    }
  }

  Future<void> _editServerUrl(AppServices services) async {
    final c = TextEditingController(text: services.api.currentBaseUrl);
    final updated = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Backend Server URL'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Enter your PC Wi-Fi URL (e.g. http://172.21.161.176:8000):', style: TextStyle(fontSize: 13)),
            const SizedBox(height: 10),
            TextField(
              controller: c,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(border: OutlineInputBorder(), hintText: 'http://192.168.1.10:8000'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, AppConfig.apiBaseUrl), child: const Text('Reset')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Save')),
        ],
      ),
    );
    if (updated == null || updated.isEmpty) return;
    await services.prefs.setString(prefServerBaseUrl, updated);
    services.api.updateBaseUrl(updated);
    ref.invalidate(farmsProvider);
    ref.invalidate(alertsProvider);
    ref.invalidate(profileProvider);
    if (mounted) {
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Server URL set to ${services.api.currentBaseUrl}')));
    }
  }

  Future<void> _editAiSettings(AppServices services) async {
    final urlCtrl = TextEditingController(text: services.aiVision.currentBaseUrl);
    final modelCtrl = TextEditingController(text: services.aiVision.currentModel);
    final keyCtrl = TextEditingController();
    final res = await showDialog<Map<String, String>>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('AI Vision Server'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('OpenAI-compatible HTTPS endpoint & vision model:', style: TextStyle(fontSize: 12.5)),
              const SizedBox(height: 10),
              TextField(
                controller: urlCtrl,
                decoration: const InputDecoration(labelText: 'Base URL (https://...)', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: modelCtrl,
                decoration: const InputDecoration(labelText: 'Vision Model', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: keyCtrl,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'API Key (leave blank to keep current)',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, {'reset': '1'}),
            child: const Text('Reset Default'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, {
              'url': urlCtrl.text.trim(),
              'model': modelCtrl.text.trim(),
              'key': keyCtrl.text.trim(),
            }),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (res == null) return;
    if (res['reset'] == '1') {
      await services.prefs.remove(prefAiBaseUrl);
      await services.prefs.remove(prefAiModel);
      await services.tokens.writeSecret(secretAiApiKey, null);
    } else {
      if (res['url'] != null && res['url']!.isNotEmpty) {
        await services.prefs.setString(prefAiBaseUrl, res['url']!);
      }
      if (res['model'] != null && res['model']!.isNotEmpty) {
        await services.prefs.setString(prefAiModel, res['model']!);
      }
      if (res['key'] != null && res['key']!.isNotEmpty) {
        await services.tokens.writeSecret(secretAiApiKey, res['key']!);
      }
    }
    if (mounted) {
      setState(() => _aiTestMsg = null);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('AI Vision settings updated.')));
    }
  }

  Future<void> _testAiServer(AppServices services) async {
    setState(() {
      _testingAi = true;
      _aiTestMsg = null;
    });
    final msg = await services.aiVision.testConnection();
    if (mounted) {
      setState(() {
        _testingAi = false;
        _aiTestMsg = msg;
      });
    }
  }

  Future<void> _clearLocalScans() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete all local scans?'),
        content: const Text('This removes all locally stored scan records from your device.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.riskHigh),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete All'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(servicesProvider).db.deleteAllScans();
    ref.read(scansVersionProvider.notifier).state++;
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Local scan records removed.')));
    }
  }

  Future<void> _deleteAccount() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete account permanently?'),
        content: const Text('All server farms, alerts, and synced history will be removed.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.riskHigh),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete Account'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(repoProvider).deleteAccount();
      await ref.read(sessionProvider.notifier).signOut(deleteLocalData: true);
      if (mounted) context.go('/login');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Delete failed: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final services = ref.watch(servicesProvider);
    final session = ref.watch(sessionProvider);
    final themeMode = ref.watch(themeModeProvider);
    final profileAsync = ref.watch(profileProvider);
    final pendingCount = ref.watch(pendingSyncCountProvider).valueOrNull ?? 0;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final muted = isDark ? const Color(0xFF94A3B8) : AppColors.neutral;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          // 1. Appearance / Light & Dark Theme
          const _SectionHeader('Appearance'),
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('App Theme', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                  const SizedBox(height: 10),
                  SegmentedButton<ThemeMode>(
                    segments: const [
                      ButtonSegment(value: ThemeMode.system, icon: Icon(Icons.brightness_auto), label: Text('System')),
                      ButtonSegment(value: ThemeMode.light, icon: Icon(Icons.light_mode_outlined), label: Text('Light')),
                      ButtonSegment(value: ThemeMode.dark, icon: Icon(Icons.dark_mode_outlined), label: Text('Dark')),
                    ],
                    selected: {themeMode},
                    onSelectionChanged: (s) => ref.read(themeModeProvider.notifier).setMode(s.first),
                  ),
                ],
              ),
            ),
          ),

          // 2. Farms & Plots
          const SizedBox(height: 18),
          const _SectionHeader('Farms & Field Risk'),
          Card(
            margin: EdgeInsets.zero,
            child: ListTile(
              leading: const Icon(Icons.agriculture, color: AppColors.green),
              title: const Text('Manage Farms', style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(session.signedIn ? 'Add plots, coordinates & crop types' : 'Sign in to manage farms'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push(session.signedIn ? '/farms' : '/login'),
            ),
          ),

          // 3. Alerts & Notifications
          if (session.signedIn) ...[
            const SizedBox(height: 18),
            const _SectionHeader('Early Warning Notifications'),
            Card(
              margin: EdgeInsets.zero,
              child: profileAsync.when(
                loading: () => const Padding(padding: EdgeInsets.all(16), child: LinearProgressIndicator()),
                error: (_, __) => const ListTile(title: Text('Notification preferences unavailable offline')),
                data: (cached) {
                  final p = cached?.data;
                  if (p == null) return const SizedBox.shrink();
                  return Column(
                    children: [
                      SwitchListTile(
                        title: const Text('Push & Weather Alerts'),
                        subtitle: const Text('Receive alerts when disease risk rises'),
                        value: p.notificationsEnabled,
                        onChanged: _savingNotifs ? null : (v) => _updateNotif(enabled: v),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        title: const Text('Minimum Alert Severity'),
                        trailing: DropdownButton<String>(
                          value: p.minAlertSeverity,
                          underline: const SizedBox.shrink(),
                          items: const [
                            DropdownMenuItem(value: 'low', child: Text('Low')),
                            DropdownMenuItem(value: 'moderate', child: Text('Moderate')),
                            DropdownMenuItem(value: 'high', child: Text('High only')),
                          ],
                          onChanged: _savingNotifs ? null : (v) => v == null ? null : _updateNotif(minSeverity: v),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],

          // 4. On-Device ML Model & Knowledge Base Info
          const SizedBox(height: 18),
          const _SectionHeader('On-Device AI Model & Knowledge Base'),
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _InfoRow('Model Version', services.classifier.meta.modelVersion, muted),
                  const SizedBox(height: 6),
                  _InfoRow('Classes', '${services.classifier.meta.labels.length} (${services.labels.displayName})', muted),
                  const SizedBox(height: 6),
                  _InfoRow('AI Second Opinion', services.aiVision.isConfigured ? services.aiVision.currentModel : 'Not configured', muted),
                  const SizedBox(height: 6),
                  _InfoRow('Knowledge Base', services.knowledgeBase.version, muted),
                  const SizedBox(height: 6),
                  _InfoRow('Decision Table', services.decisions.version, muted),
                ],
              ),
            ),
          ),

          // 5. Sync & Local Data
          const SizedBox(height: 18),
          const _SectionHeader('Sync, Server & Privacy'),
          Card(
            margin: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.wifi, color: AppColors.green),
                  title: const Text('PC Wi-Fi Backend URL'),
                  subtitle: Text(services.api.currentBaseUrl),
                  trailing: const Icon(Icons.edit_outlined),
                  onTap: () => _editServerUrl(services),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.auto_awesome, color: AppColors.green),
                  title: const Text('AI Vision Server & Model'),
                  subtitle: Text(_aiTestMsg ?? '${services.aiVision.currentBaseUrl}\n${services.aiVision.currentModel}'),
                  isThreeLine: true,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_testingAi)
                        const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      else
                        TextButton(onPressed: () => _testAiServer(services), child: const Text('Test')),
                      IconButton(
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: () => _editAiSettings(services),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.cloud_sync_outlined, color: AppColors.green),
                  title: const Text('Cloud Metadata Sync'),
                  subtitle: Text(
                    _syncStatusMsg ??
                        services.sync.last?.describe() ??
                        (session.signedIn
                            ? '$pendingCount pending scan(s) • Photos stay on device'
                            : 'Sign in to back up diagnosis metadata'),
                  ),
                  trailing: _syncing
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                      : TextButton(
                          onPressed: session.signedIn ? _syncNow : () => context.go('/login'),
                          child: Text(session.signedIn ? 'Sync' : 'Sign In'),
                        ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.delete_sweep_outlined, color: AppColors.riskModerate),
                  title: const Text('Clear Local Scans'),
                  subtitle: const Text('Remove all offline scan records on this device'),
                  onTap: _clearLocalScans,
                ),
                if (session.signedIn) ...[
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.logout, color: AppColors.riskHigh),
                    title: const Text('Sign Out'),
                    onTap: () async {
                      await ref.read(sessionProvider.notifier).signOut();
                      if (context.mounted) context.go('/login');
                    },
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.person_remove_outlined, color: AppColors.riskHigh),
                    title: const Text('Delete Account', style: TextStyle(color: AppColors.riskHigh)),
                    onTap: _deleteAccount,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(S.disclaimer, textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: muted)),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title);
  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        title.toUpperCase(),
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
          color: Theme.of(context).brightness == Brightness.dark ? AppColors.cyan : AppColors.neutral,
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow(this.label, this.value, this.muted);
  final String label;
  final String value;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(label, style: TextStyle(fontSize: 13, color: muted)),
        const Spacer(),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}
