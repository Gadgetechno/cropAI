import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:go_router/go_router.dart';

import '../app/providers.dart';
import '../core/theme.dart';
import '../data/api_client.dart';

class FarmsScreen extends ConsumerWidget {
  const FarmsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final farmsAsync = ref.watch(farmsProvider);
    final selectedId = ref.watch(selectedFarmIdProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('My Farms'),
        actions: [
          IconButton(
            tooltip: 'Add farm',
            icon: const Icon(Icons.add_location_alt_outlined),
            onPressed: () => _openAddSheet(context, ref),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openAddSheet(context, ref),
        backgroundColor: AppColors.green,
        foregroundColor: AppColors.white,
        icon: const Icon(Icons.add),
        label: const Text('Add Farm'),
      ),
      body: farmsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.cloud_off, size: 48, color: AppColors.riskHigh),
                const SizedBox(height: 12),
                Text('Could not load farms: $e', textAlign: TextAlign.center),
                const SizedBox(height: 12),
                OutlinedButton(onPressed: () => ref.invalidate(farmsProvider), child: const Text('Retry')),
              ],
            ),
          ),
        ),
        data: (cached) {
          final farms = cached.data;
          final activeId = selectedId ?? farms.firstOrNull?.id;

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
            children: [
              // Privacy & summary banner
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: AppGradients.heroNavy,
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.neonLime.withAlpha(30),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(Icons.agriculture, color: AppColors.neonLime, size: 28),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${farms.length} ${farms.length == 1 ? 'Farm Plot' : 'Farm Plots'}',
                            style: const TextStyle(color: AppColors.white, fontSize: 18, fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 3),
                          const Text(
                            'Weather queries use ~11 km coarse coordinates; exact GPS stays encrypted.',
                            style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              if (farms.isEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      children: [
                        Icon(Icons.landscape_outlined, size: 52, color: AppColors.neutral.withAlpha(130)),
                        const SizedBox(height: 12),
                        const Text('No farms configured yet', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                        const SizedBox(height: 6),
                        const Text(
                          'Add a farm location to unlock live weather forecasts and early disease risk alerts.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.neutral, fontSize: 13),
                        ),
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          onPressed: () => _openAddSheet(context, ref),
                          icon: const Icon(Icons.add_location_alt),
                          label: const Text('Add Your First Farm'),
                        ),
                      ],
                    ),
                  ),
                )
              else
                for (final f in farms) ...[
                  Card(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                      side: BorderSide(
                        color: f.id == activeId ? AppColors.green : AppColors.border,
                        width: f.id == activeId ? 2 : 1,
                      ),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () {
                        ref.read(selectedFarmIdProvider.notifier).select(f.id);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Active farm set to ${f.name}')),
                        );
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  f.id == activeId ? Icons.radio_button_checked : Icons.radio_button_off,
                                  color: f.id == activeId ? AppColors.green : AppColors.neutral,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(f.name, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700)),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: AppColors.greenSoft,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    f.cropCode.toUpperCase(),
                                    style: const TextStyle(color: AppColors.forest, fontSize: 11, fontWeight: FontWeight.w700),
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline, color: AppColors.riskHigh, size: 20),
                                  onPressed: () => _confirmDelete(context, ref, f.id, f.name),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 12,
                              runSpacing: 4,
                              children: [
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.place_outlined, size: 15, color: AppColors.neutral),
                                    const SizedBox(width: 4),
                                    Text(
                                      '${f.coarseLocation ?? 'Plot'} (${f.latitude.toStringAsFixed(1)}, ${f.longitude.toStringAsFixed(1)})',
                                      style: const TextStyle(fontSize: 12.5, color: AppColors.neutral),
                                    ),
                                  ],
                                ),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.schedule, size: 15, color: AppColors.neutral),
                                    const SizedBox(width: 4),
                                    Text(f.timezone, style: const TextStyle(fontSize: 12.5, color: AppColors.neutral)),
                                  ],
                                ),
                              ],
                            ),
                            if (f.id == activeId) ...[
                              const SizedBox(height: 12),
                              OutlinedButton.icon(
                                onPressed: () => context.go('/weather'),
                                icon: const Icon(Icons.cloud_outlined, size: 18),
                                label: const Text('View Weather & Disease Risk'),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
            ],
          );
        },
      ),
    );
  }

  void _openAddSheet(BuildContext context, WidgetRef ref) {
    final nameC = TextEditingController();
    final latC = TextEditingController();
    final lonC = TextEditingController();
    final locC = TextEditingController();

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Add Farm Plot', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
              const SizedBox(height: 14),
              TextField(
                controller: nameC,
                decoration: const InputDecoration(labelText: 'Farm / Plot Name', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: latC,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                      decoration: const InputDecoration(labelText: 'Latitude', border: OutlineInputBorder()),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: lonC,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                      decoration: const InputDecoration(labelText: 'Longitude', border: OutlineInputBorder()),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: locC,
                decoration: const InputDecoration(labelText: 'Region / District (optional)', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: () async {
                  final lat = double.tryParse(latC.text.trim());
                  final lon = double.tryParse(lonC.text.trim());
                  if (nameC.text.trim().isEmpty || lat == null || lon == null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Enter a farm name and valid coordinates.')),
                    );
                    return;
                  }
                  Navigator.pop(ctx);
                  try {
                    final tz = await FlutterTimezone.getLocalTimezone();
                    final created = await ref.read(repoProvider).createFarm(
                          name: nameC.text.trim(),
                          latitude: lat,
                          longitude: lon,
                          timezone: tz,
                          coarseLocation: locC.text.trim().isEmpty ? null : locC.text.trim(),
                          cropCode: 'tomato',
                        );
                    await ref.read(selectedFarmIdProvider.notifier).select(created.id);
                    ref.invalidate(farmsProvider);
                  } on ApiException catch (e) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
                    }
                  }
                },
                icon: const Icon(Icons.check),
                label: const Text('Save Farm'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _confirmDelete(BuildContext context, WidgetRef ref, String id, String name) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove Farm?'),
        content: Text('Delete "$name"? Cached weather for this plot will be removed.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await ref.read(repoProvider).deleteFarm(id);
              ref.invalidate(farmsProvider);
            },
            child: const Text('Delete', style: TextStyle(color: AppColors.riskHigh)),
          ),
        ],
      ),
    );
  }
}
