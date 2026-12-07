import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/responsive.dart';
import '../../core/theme.dart';
import '../../models/sensor_sample.dart';
import '../../providers/ble_controller.dart';
import '../../providers/config_controller.dart';
import '../../providers/signal_controller.dart';
import '../widgets/connection_card.dart';
import '../widgets/signal_chart_card.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  static const _colors = {
    SignalKind.gsr: SignalColors.gsr,
    SignalKind.hr: SignalColors.hr,
    SignalKind.spo2: SignalColors.spo2,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final signals = ref.watch(signalProvider);
    final cfg = ref.watch(configProvider);
    final connected =
        ref.watch(bleControllerProvider.select((s) => s.isConnected));

    final kinds = <SignalKind>[
      if (cfg.useGsr) SignalKind.gsr,
      if (cfg.useHr) SignalKind.hr,
      if (cfg.useSpo2) SignalKind.spo2,
    ];

    return LayoutBuilder(builder: (context, c) {
      final pad = Breakpoints.pagePadding(c.maxWidth);
      final cols = Breakpoints.chartColumns(c.maxWidth - pad * 2);
      const gap = 16.0;
      final cardWidth = ((c.maxWidth - pad * 2).clamp(0, 1400) - gap * (cols - 1)) / cols;

      return SingleChildScrollView(
        padding: EdgeInsets.all(pad),
        child: PageContainer(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ConnectionCard(),
              const SizedBox(height: gap),
              if (kinds.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'No signals selected. Enable at least one in Configuration.',
                    ),
                  ),
                )
              else
                Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: [
                    for (final k in kinds)
                      SizedBox(
                        width: cardWidth,
                        child: RepaintBoundary(
                          child: SignalChartCard(
                            kind: k,
                            series: signals.of(k),
                            color: _colors[k]!,
                            connected: connected,
                          ),
                        ),
                      ),
                  ],
                ),
              const SizedBox(height: gap),
              _SessionFooter(
                samples: signals.sampleCount,
                elapsed: signals.elapsed,
              ),
            ],
          ),
        ),
      );
    });
  }
}

class _SessionFooter extends StatelessWidget {
  const _SessionFooter({required this.samples, required this.elapsed});

  final int samples;
  final double elapsed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final m = (elapsed ~/ 60).toString().padLeft(2, '0');
    final s = (elapsed % 60).floor().toString().padLeft(2, '0');
    return Text(
      'Session $m:$s  •  $samples samples',
      style: theme.textTheme.bodySmall
          ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
    );
  }
}
