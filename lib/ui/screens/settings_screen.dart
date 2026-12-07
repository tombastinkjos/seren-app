import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/responsive.dart';
import '../../models/stress_result.dart';
import '../../providers/analysis_controller.dart';
import '../../providers/settings_controller.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  late final TextEditingController _name;
  late final TextEditingController _age;

  @override
  void initState() {
    super.initState();
    final s = ref.read(settingsProvider);
    _name = TextEditingController(text: s.profileName);
    _age = TextEditingController(text: s.profileAge?.toString() ?? '');
  }

  @override
  void dispose() {
    _name.dispose();
    _age.dispose();
    super.dispose();
  }

  void _saveProfile() {
    final age = int.tryParse(_age.text.trim());
    ref.read(settingsProvider.notifier).saveProfile(
          name: _name.text.trim(),
          age: (age != null && age > 0 && age < 120) ? age : null,
        );
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Profile saved')));
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final history = ref.watch(analysisProvider.select((a) => a.history));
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
              Card(
                child: SwitchListTile(
                  value: settings.themeMode == ThemeMode.dark,
                  onChanged: (v) =>
                      ref.read(settingsProvider.notifier).setDark(v),
                  title: const Text('Dark theme'),
                  subtitle: const Text('Light theme is the default.'),
                  secondary: Icon(
                    settings.themeMode == ThemeMode.dark
                        ? Icons.dark_mode_outlined
                        : Icons.light_mode_outlined,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('User profile',
                          style: theme.textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _name,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(labelText: 'Name'),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _age,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Age'),
                      ),
                      const SizedBox(height: 14),
                      Align(
                        alignment: Alignment.centerRight,
                        child: FilledButton(
                          onPressed: _saveProfile,
                          child: const Text('Save profile'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text('History logs',
                              style: theme.textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w600)),
                          const Spacer(),
                          if (history.isNotEmpty)
                            TextButton(
                              onPressed: () => ref
                                  .read(analysisProvider.notifier)
                                  .clearHistory(),
                              child: const Text('Clear all'),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      if (history.isEmpty)
                        Text(
                          'No analyses logged yet.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        )
                      else
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 360),
                          child: ListView.separated(
                            shrinkWrap: true,
                            itemCount: history.length,
                            separatorBuilder: (_, __) => const Divider(),
                            itemBuilder: (_, i) {
                              final r = history[i];
                              return ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                leading: Icon(Icons.circle,
                                    size: 12, color: r.level.color),
                                title: Text(r.level.label),
                                subtitle: Text(
                                    '${r.modelLabel}  •  ${r.source}'),
                                trailing: Text(
                                  DateFormat('d MMM yyyy, HH:mm')
                                      .format(r.timestamp),
                                  style: theme.textTheme.bodySmall,
                                ),
                              );
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'SEREN v1.0.0  •  For wellness insight only; not a medical device.',
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      );
    });
  }
}
