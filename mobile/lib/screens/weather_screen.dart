import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../core/strings.dart';
import '../core/theme.dart';
import '../data/models.dart';

class WeatherScreen extends ConsumerWidget {
  const WeatherScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final farmAsync = ref.watch(currentFarmProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Weather & Risk')),
      body: farmAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (farm) {
          if (farm == null) return _noFarm(context);
          return _WeatherBody(farm: farm, ref: ref);
        },
      ),
    );
  }

  Widget _noFarm(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_off, size: 64, color: AppColors.neutral),
            const SizedBox(height: 16),
            Text('Add a farm in Settings to see weather data',
                textAlign: TextAlign.center, style: TextStyle(color: AppColors.neutral, fontSize: 16)),
          ],
        ),
      ),
    );
  }
}

class _WeatherBody extends StatelessWidget {
  const _WeatherBody({required this.farm, required this.ref});
  final Farm farm;
  final WidgetRef ref;

  @override
  Widget build(BuildContext context) {
    final weatherAsync = ref.watch(currentWeatherProvider(farm.id));
    final forecastAsync = ref.watch(forecastProvider(farm.id));
    final riskAsync = ref.watch(riskProvider(farm.id));

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(currentWeatherProvider(farm.id));
        ref.invalidate(forecastProvider(farm.id));
        ref.invalidate(riskProvider(farm.id));
      },
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Farm info
          Row(
            children: [
              const Icon(Icons.location_on, color: AppColors.green, size: 20),
              const SizedBox(width: 6),
              Text(farm.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
              if (farm.coarseLocation != null) ...[
                const SizedBox(width: 8),
                Text(farm.coarseLocation!, style: TextStyle(color: AppColors.neutral, fontSize: 13)),
              ],
            ],
          ),
          const SizedBox(height: 16),

          // Current weather
          weatherAsync.when(
            loading: () => const Card(child: Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))),
            error: (e, _) => _ErrorCard('Weather unavailable', e.toString()),
            data: (cached) => _CurrentWeatherCard(weather: cached.data, fromCache: cached.fromCache),
          ),

          const SizedBox(height: 12),

          // Risk assessment
          riskAsync.when(
            loading: () => const SizedBox.shrink(),
            error: (_, __) => const SizedBox.shrink(),
            data: (cached) => _RiskCard(risk: cached.data),
          ),

          const SizedBox(height: 12),

          // Forecast
          forecastAsync.when(
            loading: () => const Card(child: Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))),
            error: (e, _) => _ErrorCard('Forecast unavailable', e.toString()),
            data: (cached) => _ForecastCard(forecast: cached.data),
          ),
        ],
      ),
    );
  }
}

class _CurrentWeatherCard extends StatelessWidget {
  const _CurrentWeatherCard({required this.weather, required this.fromCache});
  final CurrentWeather weather;
  final bool fromCache;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.thermostat, color: AppColors.green, size: 20),
                const SizedBox(width: 8),
                Text('Current Weather',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                if (fromCache) ...[
                  const Spacer(),
                  Chip(
                    label: const Text('Cached', style: TextStyle(fontSize: 11)),
                    visualDensity: VisualDensity.compact,
                    backgroundColor: AppColors.riskModerate.withAlpha(25),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _WeatherItem(Icons.thermostat, '${weather.temperatureC?.toStringAsFixed(1) ?? '-'}°C', 'Temperature'),
                _WeatherItem(Icons.water_drop, '${weather.humidity?.toStringAsFixed(0) ?? '-'}%', 'Humidity'),
                _WeatherItem(Icons.grain, '${weather.precipitationMm?.toStringAsFixed(1) ?? '0'} mm', 'Rainfall'),
                _WeatherItem(Icons.air, '${weather.windKmh?.toStringAsFixed(0) ?? '-'} km/h', 'Wind'),
              ],
            ),
            if (weather.isDemo) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.riskModerate.withAlpha(20),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text('Demo data — not real weather',
                    style: TextStyle(fontSize: 12, color: AppColors.riskModerate)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _WeatherItem extends StatelessWidget {
  const _WeatherItem(this.icon, this.value, this.label);
  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(icon, size: 28, color: AppColors.green),
        const SizedBox(height: 6),
        Text(value, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
        Text(label, style: TextStyle(fontSize: 11, color: AppColors.neutral)),
      ],
    );
  }
}

class _RiskCard extends StatelessWidget {
  const _RiskCard({required this.risk});
  final RiskResult risk;

  @override
  Widget build(BuildContext context) {
    final riskColor = switch (risk.riskLevel) {
      'low' => AppColors.riskLow,
      'moderate' => AppColors.riskModerate,
      'high' => AppColors.riskHigh,
      _ => AppColors.neutral,
    };

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.shield_outlined, color: riskColor, size: 20),
                const SizedBox(width: 8),
                Text('Disease Risk',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: riskColor.withAlpha(25),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(S.riskLevel(risk.riskLevel),
                      style: TextStyle(color: riskColor, fontWeight: FontWeight.w600, fontSize: 13)),
                ),
              ],
            ),
            if (risk.status == 'ok' && risk.diseases.isNotEmpty) ...[
              const SizedBox(height: 12),
              ...risk.diseases.map((d) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Icon(Icons.bug_report_outlined, size: 16, color: riskColor),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(S.diseaseNames[d.diseaseCode] ?? d.diseaseCode,
                              style: const TextStyle(fontWeight: FontWeight.w500)),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: switch (d.riskLevel) {
                              'low' => AppColors.riskLow,
                              'moderate' => AppColors.riskModerate,
                              'high' => AppColors.riskHigh,
                              _ => AppColors.neutral,
                            }
                                .withAlpha(25),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(S.riskLevel(d.riskLevel),
                              style: TextStyle(
                                  fontSize: 11,
                                  color: switch (d.riskLevel) {
                                    'low' => AppColors.riskLow,
                                    'moderate' => AppColors.riskModerate,
                                    'high' => AppColors.riskHigh,
                                    _ => AppColors.neutral,
                                  })),
                        ),
                      ],
                    ),
                  )),
              const SizedBox(height: 4),
              Text('${risk.horizonDays}-day outlook • ${risk.method}',
                  style: TextStyle(fontSize: 12, color: AppColors.neutral)),
            ],
            if (risk.status != 'ok') ...[
              const SizedBox(height: 8),
              Text('Risk assessment is currently unavailable.',
                  style: TextStyle(color: AppColors.neutral)),
            ],
            const SizedBox(height: 8),
            Text(risk.disclaimer, style: TextStyle(fontSize: 11, color: AppColors.neutral, fontStyle: FontStyle.italic)),
          ],
        ),
      ),
    );
  }
}

class _ForecastCard extends StatelessWidget {
  const _ForecastCard({required this.forecast});
  final Forecast forecast;

  @override
  Widget build(BuildContext context) {
    final days = forecast.days.take(7).toList();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.calendar_today, color: AppColors.green, size: 20),
                const SizedBox(width: 8),
                Text('7-Day Forecast',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
              ],
            ),
            const SizedBox(height: 12),
            ...days.map((d) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      SizedBox(
                          width: 80,
                          child: Text(_dayLabel(d.date),
                              style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 13))),
                      Expanded(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            Text('${d.tMin?.toStringAsFixed(0) ?? '-'}° / ${d.tMax?.toStringAsFixed(0) ?? '-'}°',
                                style: const TextStyle(fontSize: 13)),
                            Row(
                              children: [
                                const Icon(Icons.water_drop, size: 14, color: Colors.blue),
                                Text(' ${d.precipitationMm?.toStringAsFixed(1) ?? '0'} mm',
                                    style: const TextStyle(fontSize: 12)),
                              ],
                            ),
                            Text('${d.meanRh?.toStringAsFixed(0) ?? '-'}% RH',
                                style: TextStyle(fontSize: 12, color: AppColors.neutral)),
                          ],
                        ),
                      ),
                    ],
                  ),
                )),
          ],
        ),
      ),
    );
  }

  String _dayLabel(DateTime d) {
    final now = DateTime.now();
    if (d.year == now.year && d.month == now.month && d.day == now.day) return 'Today';
    final tm = now.add(const Duration(days: 1));
    if (d.year == tm.year && d.month == tm.month && d.day == tm.day) return 'Tomorrow';
    const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return '${names[d.weekday - 1]} ${d.day}';
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard(this.title, this.message);
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(Icons.error_outline, color: AppColors.riskHigh),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text(message, style: TextStyle(fontSize: 12, color: AppColors.neutral)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
