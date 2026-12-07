import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/analysis_controller.dart';
import '../providers/ble_controller.dart';
import '../providers/settings_controller.dart';
import 'screens/analysis_screen.dart';
import 'screens/config_screen.dart';
import 'screens/dashboard_screen.dart';
import 'screens/settings_screen.dart';
import 'widgets/connection_card.dart';

class _Destination {
  const _Destination(this.title, this.icon, this.selectedIcon);
  final String title;
  final IconData icon;
  final IconData selectedIcon;
}

const _destinations = [
  _Destination('Dashboard', Icons.monitor_heart_outlined, Icons.monitor_heart),
  _Destination('Analysis', Icons.insights_outlined, Icons.insights),
  _Destination('Configuration', Icons.tune_outlined, Icons.tune),
  _Destination('Settings', Icons.settings_outlined, Icons.settings),
];

const _screens = <Widget>[
  DashboardScreen(),
  AnalysisScreen(),
  ConfigScreen(),
  SettingsScreen(),
];

/// Hosts the side panel. Below 1000px it is a hamburger drawer; on wide
/// screens the same panel is pinned open (the hamburger still toggles it).
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  bool _pinnedOpen = true;

  @override
  Widget build(BuildContext context) {
    final index = ref.watch(navIndexProvider);
    final ble = ref.watch(bleControllerProvider);

    // Keep the analysis controller alive so its timer runs on every page.
    ref.watch(analysisProvider);

    return LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth >= 1000;
      final panel = _SidePanel(
        index: index,
        onSelect: (i) {
          ref.read(navIndexProvider.notifier).select(i);
          if (!wide) Navigator.of(context).maybePop();
        },
      );

      return Scaffold(
        key: _scaffoldKey,
        appBar: AppBar(
          leading: IconButton(
            tooltip: 'Menu',
            icon: const Icon(Icons.menu),
            onPressed: () {
              if (wide) {
                setState(() => _pinnedOpen = !_pinnedOpen);
              } else {
                _scaffoldKey.currentState?.openDrawer();
              }
            },
          ),
          title: Text(_destinations[index].title),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Center(child: ConnectionStatusChip(state: ble)),
            ),
          ],
        ),
        drawer: wide ? null : Drawer(child: panel),
        body: Row(
          children: [
            if (wide && _pinnedOpen)
              SizedBox(
                width: 260,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    border: Border(
                      right: BorderSide(
                        color: Theme.of(context).dividerTheme.color ??
                            Colors.black12,
                      ),
                    ),
                  ),
                  child: panel,
                ),
              ),
            Expanded(
              // Keep screens mounted so charts and forms keep their state.
              child: IndexedStack(index: index, children: _screens),
            ),
          ],
        ),
      );
    });
  }
}

class _SidePanel extends StatelessWidget {
  const _SidePanel({required this.index, required this.onSelect});

  final int index;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.favorite_border,
                    color: theme.colorScheme.onPrimary,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'SEREN',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.2,
                      ),
                    ),
                    Text(
                      'Stress monitoring',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(),
          const SizedBox(height: 8),
          for (var i = 0; i < _destinations.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
              child: ListTile(
                selected: i == index,
                selectedTileColor:
                    theme.colorScheme.primary.withValues(alpha: 0.10),
                leading: Icon(
                  i == index
                      ? _destinations[i].selectedIcon
                      : _destinations[i].icon,
                ),
                title: Text(
                  _destinations[i].title,
                  style: TextStyle(
                    fontWeight: i == index ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
                onTap: () => onSelect(i),
              ),
            ),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Text(
              'For wellness insight only. Not a medical device.',
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}
