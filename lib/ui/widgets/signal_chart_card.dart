import 'dart:math';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../models/sensor_sample.dart';
import '../../providers/signal_controller.dart';

/// One real-time graph with the current value and running average.
class SignalChartCard extends StatelessWidget {
  const SignalChartCard({
    super.key,
    required this.kind,
    required this.series,
    required this.color,
    required this.connected,
  });

  final SignalKind kind;
  final SignalSeries series;
  final Color color;
  final bool connected;

  static double _minSpan(SignalKind k) => switch (k) {
        SignalKind.gsr => 1.0,
        SignalKind.hr => 10.0,
        SignalKind.spo2 => 2.0,
      };

  String _fmt(double? v) =>
      v == null || v.isNaN ? '--' : v.toStringAsFixed(kind.decimals);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                ),
                const SizedBox(width: 8),
                Text(
                  kind.label,
                  style: theme.textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: _Metric(
                    caption: 'Current',
                    value: _fmt(series.latest),
                    unit: kind.unit,
                    big: true,
                    color: scheme.onSurface,
                  ),
                ),
                _Metric(
                  caption: 'Running avg',
                  value: _fmt(series.mean),
                  unit: kind.unit,
                  color: color,
                ),
              ],
            ),
            const SizedBox(height: 14),
            SizedBox(height: 180, child: _buildChart(context)),
          ],
        ),
      ),
    );
  }

  Widget _buildChart(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    if (series.isEmpty) {
      return Center(
        child: Text(
          connected ? 'Waiting for data…' : 'Connect a device to start plotting',
          style: Theme.of(context)
              .textTheme
              .bodySmall
              ?.copyWith(color: scheme.onSurfaceVariant),
        ),
      );
    }

    final t = series.times;
    final v = series.values;
    final spots = <FlSpot>[
      for (var i = 0; i < t.length; i++)
        v[i].isNaN ? FlSpot.nullSpot : FlSpot(t[i], v[i]),
    ];

    final valid = v.where((x) => !x.isNaN);
    double minY = 0, maxY = 1;
    if (valid.isNotEmpty) {
      final lo = valid.reduce(min);
      final hi = valid.reduce(max);
      final span = max(hi - lo, _minSpan(kind));
      final mid = (hi + lo) / 2;
      minY = mid - span * 0.65;
      maxY = mid + span * 0.65;
      if (kind == SignalKind.spo2) maxY = min(maxY, 100.5);
      if (kind == SignalKind.gsr) minY = max(minY, 0);
    }

    final minX = t.first;
    final maxX = max(t.last, minX + 1);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: LineChart(
            duration: Duration.zero,
            LineChartData(
              minX: minX,
              maxX: maxX,
              minY: minY,
              maxY: maxY,
              clipData: const FlClipData.all(),
              lineTouchData: const LineTouchData(enabled: false),
              borderData: FlBorderData(show: false),
              gridData: FlGridData(
                show: true,
                drawVerticalLine: false,
                getDrawingHorizontalLine: (_) => FlLine(
                  color: scheme.outlineVariant.withValues(alpha: 0.5),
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
                    reservedSize: 40,
                    getTitlesWidget: (value, meta) {
                      if (value == meta.min || value == meta.max) {
                        return const SizedBox.shrink();
                      }
                      return SideTitleWidget(
                        axisSide: meta.axisSide,
                        child: Text(
                          value.toStringAsFixed(kind.decimals),
                          style: TextStyle(
                            fontSize: 10,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              lineBarsData: [
                LineChartBarData(
                  spots: spots,
                  isCurved: true,
                  curveSmoothness: 0.12,
                  preventCurveOverShooting: true,
                  color: color,
                  barWidth: 2,
                  dotData: const FlDotData(show: false),
                  belowBarData: BarAreaData(
                    show: true,
                    color: color.withValues(alpha: 0.08),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Last ${(t.last - t.first).round()} s',
          style: Theme.of(context)
              .textTheme
              .labelSmall
              ?.copyWith(color: scheme.onSurfaceVariant),
        ),
      ],
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({
    required this.caption,
    required this.value,
    required this.unit,
    required this.color,
    this.big = false,
  });

  final String caption;
  final String value;
  final String unit;
  final Color color;
  final bool big;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          caption,
          style: theme.textTheme.labelSmall
              ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 2),
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              value,
              style: (big
                      ? theme.textTheme.headlineMedium
                      : theme.textTheme.titleLarge)
                  ?.copyWith(
                fontWeight: FontWeight.w600,
                color: color,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(width: 4),
            Text(
              unit,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ],
    );
  }
}
