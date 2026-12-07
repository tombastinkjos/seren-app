import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/ble_controller.dart';
import '../../services/ble_service.dart';

Future<void> showDevicePicker(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (_) => const _DevicePickerDialog(),
  );
}

class _DevicePickerDialog extends ConsumerStatefulWidget {
  const _DevicePickerDialog();

  @override
  ConsumerState<_DevicePickerDialog> createState() =>
      _DevicePickerDialogState();
}

class _DevicePickerDialogState extends ConsumerState<_DevicePickerDialog> {
  late final BleController _ble;

  @override
  void initState() {
    super.initState();
    _ble = ref.read(bleControllerProvider.notifier);
    Future.microtask(_ble.startScan);
  }

  @override
  void dispose() {
    // Stop scanning when the dialog goes away.
    Future.microtask(_ble.stopScan);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ble = ref.watch(bleControllerProvider);
    final theme = Theme.of(context);
    final scanning = ble.status == BleStatus.scanning;

    // Close automatically once connected.
    ref.listen(bleControllerProvider.select((s) => s.status), (_, next) {
      if (next == BleStatus.connected && Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
    });

    return AlertDialog(
      title: Row(
        children: [
          const Expanded(child: Text('Connect to SEREN')),
          IconButton(
            tooltip: 'Scan again',
            onPressed: scanning ? null : () => _ble.startScan(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (scanning) const LinearProgressIndicator(minHeight: 2),
            if (ble.error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  ble.error!,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            const SizedBox(height: 8),
            Flexible(
              child: ble.scanResults.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Center(
                        child: Text(
                          scanning
                              ? 'Searching for nearby devices…'
                              : 'No devices found.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      itemCount: ble.scanResults.length,
                      separatorBuilder: (_, __) => const Divider(),
                      itemBuilder: (context, i) {
                        final r = ble.scanResults[i];
                        final isSeren = BleScanner.isSeren(r);
                        return ListTile(
                          leading: Icon(
                            isSeren ? Icons.watch : Icons.bluetooth,
                            color: isSeren ? theme.colorScheme.primary : null,
                          ),
                          title: Text(BleScanner.nameOf(r)),
                          subtitle: Text('${r.device.remoteId.str}  •  ${r.rssi} dBm'),
                          trailing: isSeren
                              ? const Chip(
                                  label: Text('SEREN'),
                                  visualDensity: VisualDensity.compact,
                                )
                              : null,
                          onTap: () => _ble.connect(r),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: () => _ble.connectDemo(),
          icon: const Icon(Icons.science_outlined),
          label: const Text('Use demo simulator'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }
}
