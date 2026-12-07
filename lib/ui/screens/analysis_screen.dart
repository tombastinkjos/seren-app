import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/responsive.dart';
import '../../models/app_config.dart';
import '../../models/stress_result.dart';
import '../../providers/analysis_controller.dart';
import '../../providers/ble_controller.dart';
import '../../providers/config_controller.dart';
import '../widgets/stress_gauge.dart';

class AnalysisScreen extends ConsumerWidget {
  const AnalysisScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = ref.watch(analysisProvider);
    final cfg = ref.watch(configProvider);
    final connected =
        ref.watch(bleControllerProvider.select((s) => s.isConnected));

    return LayoutBuilder(builder: (context, c) {
      final pad = Breakpoints.pagePadding(c.maxWidth);
      final wide = c.maxWidth >= 980;

      final prediction = _PredictionCard(result: a.latest, busy: a.busy);
      final controls = _RunCard(
        connected: connected,
        busy: a.busy,
        error: a.error,
        modelLabel: cfg.model.label,
        windowSeconds: cfg.windowSeconds,
        auto: cfg.autoAnalyze,
        onRun: () => ref.read(analysisProvider.notifier).run(),
      );
      final history = _HistoryCard(
        items: a.history,
        onClear: () => ref.read(analysisProvider.notifier).clearHistory(),
      );

      return SingleChildScrollView(
        padding: EdgeInsets.all(pad),
        child: PageContainer(
          child: wide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 5,
                      child: Column(children: [
                        prediction,
                        const SizedBox(height: 16),
                        controls,
                      ]),
                    ),
                    const SizedBox(width: 16),
                    Expanded(flex: 6, child: history),
                  ],
                )
              : Column(children: [
                  prediction,
                  const SizedBox(height: 16),
                  controls,
                  const SizedBox(height: 16),
                  history,
                ]),
        ),
      );
    });
  }
}

class _PredictionCard extends StatelessWidget {
  const _PredictionCard({required this.result, required this.busy});

  final StressResult? result;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final r = result;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: r == null
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Prediction',
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 18),
                  Text(
                    busy
                        ? 'Analysing…'
                        : 'No prediction yet. Connect a device and run an analysis.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text('Predicted stress level',
                          style: theme.textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w600)),
                      const Spacer(),
                      if (busy)
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: r.level.color,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        r.level.label,
                        style: theme.textTheme.displaySmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: r.level.color,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${(r.confidence * 100).round()}% confidence',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 20),
                  StressGauge(score: r.score),
                  const SizedBox(height: 20),
                  for (final l in StressLevel.values)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 84,
                            child: Text(l.label,
                                style: theme.textTheme.bodySmall),
                          ),
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: r.probabilities[l] ?? 0,
                                minHeight: 8,
                                color: l.color,
                                backgroundColor:
                                    theme.colorScheme.surfaceContainerHighest,
                              ),
                            ),
                          ),
                          SizedBox(
                            width: 48,
                            child: Text(
                              '${((r.probabilities[l] ?? 0) * 100).round()}%',
                              textAlign: TextAlign.end,
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 14),
                  Text(r.level.advice, style: theme.textTheme.bodyMedium),
                  const SizedBox(height: 14),
                  Text(
                    '${r.modelLabel}  •  ${r.source}  •  ${r.windowSeconds}s window  •  '
                    '${DateFormat.Hms().format(r.timestamp)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (r.source.contains('fallback'))
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(
                        'This result comes from a simple rule-based placeholder, '
                        'not a trained model. Set a backend URL in Configuration.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.error,
                        ),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}

class _RunCard extends StatelessWidget {
  const _RunCard({
    required this.connected,
    required this.busy,
    required this.error,
    required this.modelLabel,
    required this.windowSeconds,
    required this.auto,
    required this.onRun,
  });

  final bool connected;
  final bool busy;
  final String? error;
  final String modelLabel;
  final int windowSeconds;
  final bool auto;
  final VoidCallback onRun;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Run analysis',
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            Text(
              'Uses the last ${windowSeconds}s of streamed data with $modelLabel.'
              '${auto ? ' Auto-analysis runs every ${windowSeconds}s while connected.' : ''}',
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: (!connected || busy) ? null : onRun,
                icon: const Icon(Icons.play_arrow),
                label: Text(busy ? 'Analysing…' : 'Analyse now'),
              ),
            ),
            if (!connected)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Connect a device on the Dashboard first.',
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  error!,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.error),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _HistoryCard extends StatelessWidget {
  const _HistoryCard({required this.items, required this.onClear});

  final List<StressResult> items;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final trend = items.take(40).toList().reversed.toList();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text('History',
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w600)),
                const Spacer(),
                if (items.isNotEmpty)
                  TextButton(onPressed: onClear, child: const Text('Clear')),
              ],
            ),
            const SizedBox(height: 8),
            if (items.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  'Past predictions will appear here.',
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              )
            else ...[
              if (trend.length >= 2)
                SizedBox(
                  height: 140,
                  child: LineChart(
                    duration: Duration.zero,
                    LineChartData(
                      minY: 0,
                      maxY: 100,
                      minX: 0,
                      maxX: (trend.length - 1).toDouble(),
                      lineTouchData: const LineTouchData(enabled: false),
                      borderData: FlBorderData(show: false),
                      gridData: FlGridData(
                        drawVerticalLine: false,
                        horizontalInterval: 50,
                        getDrawingHorizontalLine: (_) => FlLine(
                          color: theme.colorScheme.outlineVariant
                              .withValues(alpha: 0.5),
                          strokeWidth: 1,
                        ),
                      ),
                      titlesData: FlTitlesData(
                        topTitles: const AxisTitles(),
                        rightTitles: const AxisTitles(),
                        bottomTitles: const AxisTitles(),
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 34,
                            interval: 50,
                            getTitlesWidget: (v, m) => SideTitleWidget(
                              axisSide: m.axisSide,
                              child: Text(
                                v == 0
                                    ? 'Low'
                                    : v == 50
                                        ? 'Mod'
                                        : 'High',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      lineBarsData: [
                        LineChartBarData(
                          spots: [
                            for (var i = 0; i < trend.length; i++)
                              FlSpot(i.toDouble(), trend[i].score),
                          ],
                          isCurved: true,
                          curveSmoothness: 0.2,
                          preventCurveOverShooting: true,
                          color: theme.colorScheme.primary,
                          barWidth: 2,
                          dotData: const FlDotData(show: false),
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 420),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const Divider(),
                  itemBuilder: (_, i) {
                    final r = items[i];
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.circle, size: 12, color: r.level.color),
                      title: Text(
                        '${r.level.label}  •  ${(r.confidence * 100).round()}%',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text('${r.modelLabel}  •  ${r.source}'),
                      trailing: Text(
                        DateFormat('d MMM, HH:mm:ss').format(r.timestamp),
                        style: theme.textTheme.bodySmall,
                      ),
                    );
                  },
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
