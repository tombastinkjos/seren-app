import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/responsive.dart';
import '../../models/app_config.dart';
import '../../providers/config_controller.dart';

class ConfigScreen extends ConsumerStatefulWidget {
  const ConfigScreen({super.key});

  @override
  ConsumerState<ConfigScreen> createState() => _ConfigScreenState();
}

class _ConfigScreenState extends ConsumerState<ConfigScreen> {
  late final TextEditingController _url;

  @override
  void initState() {
    super.initState();
    _url = TextEditingController(text: ref.read(configProvider).backendUrl);
  }

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cfg = ref.watch(configProvider);
    final ctl = ref.read(configProvider.notifier);
    final theme = Theme.of(context);

    return LayoutBuilder(builder: (context, c) {
      final pad = Breakpoints.pagePadding(c.maxWidth);

      return SingleChildScrollView(
        padding: EdgeInsets.all(pad),
        child: PageContainer(
          maxWidth: 760,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Section(
                title: 'Signals',
                subtitle: 'Choose which signals are plotted and sent to the model.',
                child: Column(
                  children: [
                    CheckboxListTile(
                      value: cfg.useGsr,
                      onChanged: (v) => ctl.toggleSignal(gsr: v),
                      title: const Text('GSR / EDA'),
                      controlAffinity: ListTileControlAffinity.leading,
                    ),
                    CheckboxListTile(
                      value: cfg.useHr,
                      onChanged: (v) => ctl.toggleSignal(hr: v),
                      title: const Text('Heart rate (BPM)'),
                      controlAffinity: ListTileControlAffinity.leading,
                    ),
                    CheckboxListTile(
                      value: cfg.useSpo2,
                      onChanged: (v) => ctl.toggleSignal(spo2: v),
                      title: const Text('SpO₂'),
                      controlAffinity: ListTileControlAffinity.leading,
                    ),
                    if (!cfg.hasAnySignal)
                      Padding(
                        padding: const EdgeInsets.all(8),
                        child: Text(
                          'Select at least one signal.',
                          style: TextStyle(color: theme.colorScheme.error),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _Section(
                title: 'Machine learning model',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DropdownButtonFormField<MlModel>(
                      // ignore: deprecated_member_use
                      value: cfg.model,
                      decoration: const InputDecoration(labelText: 'Model'),
                      items: [
                        for (final m in MlModel.values)
                          DropdownMenuItem(value: m, child: Text(m.label)),
                      ],
                      onChanged: (m) {
                        if (m != null) ctl.setModel(m);
                      },
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _url,
                      keyboardType: TextInputType.url,
                      decoration: const InputDecoration(
                        labelText: 'Python backend URL (optional)',
                        hintText: 'http://192.168.1.20:8000',
                        helperText:
                            'Leave empty to use the on-device rule-based placeholder.',
                        helperMaxLines: 2,
                      ),
                      onChanged: ctl.setBackendUrl,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _Section(
                title: 'Sensing',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _LabeledSlider(
                      label: 'Analysis window / interval',
                      valueLabel: '${cfg.windowSeconds} s',
                      value: cfg.windowSeconds.toDouble(),
                      min: 10,
                      max: 120,
                      divisions: 22,
                      onChanged: (v) => ctl.setWindow(v.round()),
                    ),
                    const SizedBox(height: 8),
                    _LabeledSlider(
                      label: 'Sampling rate',
                      valueLabel: '${cfg.sampleRateHz} Hz',
                      value: cfg.sampleRateHz.toDouble(),
                      min: 1,
                      max: 50,
                      divisions: 49,
                      onChanged: (v) => ctl.setSampleRate(v.round()),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: cfg.autoAnalyze,
                      onChanged: ctl.setAutoAnalyze,
                      title: const Text('Analyse automatically'),
                      subtitle: Text(
                        'Run the model every ${cfg.windowSeconds} s while connected.',
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerRight,
                child: OutlinedButton(
                  onPressed: () {
                    ctl.reset();
                    _url.clear();
                  },
                  child: const Text('Reset to defaults'),
                ),
              ),
            ],
          ),
        ),
      );
    });
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child, this.subtitle});

  final String title;
  final String? subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w600)),
            if (subtitle != null) ...[
              const SizedBox(height: 4),
              Text(
                subtitle!,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ],
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

class _LabeledSlider extends StatelessWidget {
  const _LabeledSlider({
    required this.label,
    required this.valueLabel,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.onChanged,
  });

  final String label;
  final String valueLabel;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(label, style: theme.textTheme.bodyMedium)),
            Text(
              valueLabel,
              style: theme.textTheme.bodyMedium
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
          ],
        ),
        Slider(
          value: value.clamp(min, max),
          min: min,
          max: max,
          divisions: divisions,
          onChanged: onChanged,
        ),
      ],
    );
  }
}
