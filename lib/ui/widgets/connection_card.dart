import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../providers/ble_controller.dart';
import 'device_picker.dart';

class ConnectionStatusChip extends StatelessWidget {
  const ConnectionStatusChip({super.key, required this.state});

  final BleState state;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (state.status) {
      BleStatus.connected =>
        (state.isDemo ? 'Demo connected' : 'Connected', StressColors.low),
      BleStatus.connecting => ('Connecting', StressColors.moderate),
      BleStatus.scanning => ('Scanning', StressColors.moderate),
      BleStatus.error => ('Error', StressColors.high),
      BleStatus.disconnected => ('Disconnected', Colors.blueGrey),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class ConnectionCard extends ConsumerWidget {
  const ConnectionCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ble = ref.watch(bleControllerProvider);
    final theme = Theme.of(context);
    final busy = ble.status == BleStatus.connecting;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: LayoutBuilder(builder: (context, c) {
          final narrow = c.maxWidth < 560;

          final info = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 10,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'Device',
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  ConnectionStatusChip(state: ble),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                ble.isConnected || busy
                    ? (ble.deviceName ?? '')
                    : 'No device connected. Graphs start after a successful connection.',
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
              if (ble.isDemo && ble.isConnected)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    'Simulated data – not a real measurement.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: StressColors.moderate,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              if (ble.error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    ble.error!,
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: StressColors.high),
                  ),
                ),
            ],
          );

          final action = ble.isConnected
              ? OutlinedButton.icon(
                  onPressed: () =>
                      ref.read(bleControllerProvider.notifier).disconnect(),
                  icon: const Icon(Icons.link_off),
                  label: const Text('Disconnect'),
                )
              : FilledButton.icon(
                  onPressed: busy ? null : () => showDevicePicker(context),
                  icon: busy
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.bluetooth_searching),
                  label: Text(busy ? 'Connecting…' : 'Connect'),
                );

          if (narrow) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                info,
                const SizedBox(height: 14),
                SizedBox(width: double.infinity, child: action),
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: info),
              const SizedBox(width: 16),
              action,
            ],
          );
        }),
      ),
    );
  }
}
