import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../phone/background_link.dart';

/// Turns connecting by itself on or off, and collects what Android wants the
/// rider to allow for it.
class AutoConnectScreen extends ConsumerStatefulWidget {
  const AutoConnectScreen({super.key});

  @override
  ConsumerState<AutoConnectScreen> createState() => _AutoConnectScreenState();
}

class _AutoConnectScreenState extends ConsumerState<AutoConnectScreen>
    with WidgetsBindingObserver {
  static const _steps = [
    (
      Permission.systemAlertWindow,
      Icons.open_in_new_rounded,
      'Open the dashboard',
      'Android calls this "Display over other apps".',
    ),
    (
      Permission.notification,
      Icons.notifications_none_rounded,
      'Show the connection',
      'A quiet notification while the app waits or is connected.',
    ),
    (
      Permission.ignoreBatteryOptimizations,
      Icons.battery_saver_rounded,
      'Keep running',
      'Stops battery saving from closing the connection.',
    ),
  ];

  final Map<Permission, bool> _allowed = {};
  bool _autostartPage = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Coming back from one of Android's pages.
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final page = await BackgroundLink.instance.hasAutostartPage();
    for (final (p, _, _, _) in _steps) {
      _allowed[p] = await p.isGranted;
    }
    if (mounted) setState(() => _autostartPage = page);
  }

  Future<void> _allow(Permission p) async {
    final r = await p.request();
    if (p == Permission.notification && r.isPermanentlyDenied) {
      await openAppSettings();
    }
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final on = ref.watch(autoConnectProvider);
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Connect automatically')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg).copyWith(
          bottom: AppSpacing.lg + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          Card(
            child: SwitchListTile(
              title: const Text('Connect when my bike is near'),
              subtitle: const Text(
                'Works with the app closed, while Bluetooth is on. The '
                'dashboard opens when your bike connects.',
              ),
              value: on,
              onChanged: ref.read(autoConnectProvider.notifier).set,
            ),
          ),
          if (on) ...[
            const SizedBox(height: AppSpacing.xl),
            Text('Allow these on your phone', style: t.titleMedium),
            const SizedBox(height: AppSpacing.md),
            Card(
              child: Column(
                children: [
                  for (final (i, (p, icon, title, why)) in _steps.indexed) ...[
                    if (i > 0) const Divider(),
                    ListTile(
                      leading: Icon(icon),
                      title: Text(title),
                      subtitle: Text(why),
                      trailing: _allowed[p] == true
                          ? const Icon(
                              Icons.check_rounded,
                              color: AppColors.textHigh,
                              semanticLabel: 'Allowed',
                            )
                          : TextButton(
                              onPressed: () => _allow(p),
                              child: const Text('Allow'),
                            ),
                    ),
                  ],
                  if (_autostartPage) ...[
                    const Divider(),
                    ListTile(
                      leading: const Icon(Icons.restart_alt_rounded),
                      title: const Text('Autostart'),
                      subtitle: const Text(
                        'Turn on XSR Connect in your phone\'s list. The app '
                        'can\'t check this one.',
                      ),
                      trailing: TextButton(
                        onPressed: BackgroundLink.instance.openAutostartPage,
                        child: const Text('Open'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              'If your phone is locked, unlock it to see the dashboard. '
              'Force stopping the app turns this off until you open it again.',
              style: t.bodyMedium,
            ),
          ],
        ],
      ),
    );
  }
}
