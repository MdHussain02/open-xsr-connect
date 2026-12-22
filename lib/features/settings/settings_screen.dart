import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../ble/telemetry.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../phone/background_link.dart';
import '../../phone/phone_forwarder.dart';
import '../../state/providers.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status =
        ref.watch(linkStatusProvider).value ?? LinkStatus.disconnected;
    final fwd = ref.watch(phoneForwarderProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg).copyWith(
          bottom: AppSpacing.lg + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          const _SectionLabel('Vehicle'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.link_rounded),
                  title: const Text('Connection'),
                  subtitle: const Text('Find and connect your bike'),
                  trailing: Text(
                    status.isConnected ? 'Connected' : 'Offline',
                    style: TextStyle(
                      color: status.isConnected
                          ? AppColors.success
                          : AppColors.textLow,
                    ),
                  ),
                  onTap: () => context.push('/connect'),
                ),
                const Divider(),
                if (BackgroundLink.instance.supported) ...[
                  ListTile(
                    leading: const Icon(Icons.bolt_rounded),
                    title: const Text('Connect automatically'),
                    subtitle: Text(
                      ref.watch(autoConnectProvider)
                          ? 'On, even with the app closed'
                          : 'Off',
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => context.push('/auto-connect'),
                  ),
                  const Divider(),
                ],
                ListTile(
                  leading: const Icon(Icons.notifications_active_rounded),
                  title: const Text('Meter notifications'),
                  subtitle: Text(_forwardSummary(fwd.settings)),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.push('/meter-notifications'),
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.data_object_rounded),
                  title: const Text('Bike data log'),
                  subtitle: const Text('Record what the bike sends'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.push('/bike-log'),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          const _SectionLabel('About'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.explore_outlined),
                  title: const Text('App tour'),
                  subtitle: const Text('How to connect and what the app does'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.push('/tour'),
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.info_outline_rounded),
                  title: const Text('About XSR Connect'),
                  subtitle: const Text('v0.3.0 · compatibility & privacy'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.push('/about'),
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.shield_outlined),
                  title: const Text('Privacy'),
                  subtitle: const Text(
                    'Rides stay on this device. Map searches and directions '
                    'use OpenStreetMap\'s online services. Petrol prices come '
                    'from a public price service.',
                  ),
                  onTap: () {},
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          Container(
            padding: const EdgeInsets.all(AppSpacing.lg),
            decoration: BoxDecoration(
              color: AppColors.warning.withValues(alpha: 0.10),
              borderRadius: AppSpacing.brLg,
              border: Border.all(
                color: AppColors.warning.withValues(alpha: 0.3),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.construction_rounded,
                  color: AppColors.warning,
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Text(
                    'This is an independent companion app. Firmware updates, '
                    'cloud sync and account features require the official app.',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

String _forwardSummary(ForwardSettings s) {
  final parts = [
    if (s.calls) 'Calls',
    if (s.notifications) 'Messages',
    if (s.phoneStatus) 'Battery & clock',
  ];
  return parts.isEmpty ? 'Off' : parts.join(' · ');
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 4, bottom: AppSpacing.sm),
    child: Text(
      text,
      style: Theme.of(context).textTheme.labelSmall,
    ),
  );
}
