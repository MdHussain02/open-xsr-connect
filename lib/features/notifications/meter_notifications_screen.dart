import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../ble/telemetry.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../phone/phone_events.dart';
import '../../phone/pairing_store.dart';
import '../../phone/phone_forwarder.dart';
import '../../state/providers.dart';

/// Settings for forwarding calls, messages and phone status to the meter.
class MeterNotificationsScreen extends ConsumerStatefulWidget {
  const MeterNotificationsScreen({super.key});

  @override
  ConsumerState<MeterNotificationsScreen> createState() =>
      _MeterNotificationsScreenState();
}

class _MeterNotificationsScreenState
    extends ConsumerState<MeterNotificationsScreen>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Coming back from Android's "Notification access" page.
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) {
      ref.read(phoneForwarderProvider.notifier).refreshPermissions();
    }
  }

  Future<void> _toggleNotifications(bool on) async {
    final fwd = ref.read(phoneForwarderProvider.notifier);
    final st = ref.read(phoneForwarderProvider);
    if (on && !st.listenerEnabled) {
      final go = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Allow notification access'),
          content: const Text(
            'To show messages on the meter, XSR Connect needs to read your '
            'notifications. Nothing leaves your phone except what is sent to '
            'your bike over Bluetooth.\n\nTurn on XSR Connect on the next '
            'screen, then come back.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Not now'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Open settings'),
            ),
          ],
        ),
      );
      if (go != true) return;
      await PhoneEvents.instance.openListenerSettings();
    }
    await fwd.update(st.settings.copyWith(notifications: on));
  }

  Future<void> _toggleCalls(bool on) async {
    final fwd = ref.read(phoneForwarderProvider.notifier);
    if (on) {
      final r = await Permission.phone.request();
      if (!r.isGranted) {
        if (r.isPermanentlyDenied) await openAppSettings();
        return;
      }
    }
    await fwd.update(
      ref.read(phoneForwarderProvider).settings.copyWith(calls: on),
    );
  }

  @override
  Widget build(BuildContext context) {
    final st = ref.watch(phoneForwarderProvider);
    final fwd = ref.read(phoneForwarderProvider.notifier);
    final s = st.settings;
    final connected =
        (ref.watch(linkStatusProvider).value ?? LinkStatus.disconnected)
            .isConnected;
    final t = Theme.of(context).textTheme;
    final supported = PhoneEvents.instance.supported;

    return Scaffold(
      appBar: AppBar(title: const Text('Meter notifications')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg).copyWith(
          bottom: AppSpacing.lg + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          if (!supported)
            const _Note(
              icon: Icons.phone_iphone_rounded,
              text: 'On iPhone, iOS sends notifications to the bike itself '
                  '(pair the bike in iOS Bluetooth settings and allow '
                  '"Share System Notifications").',
            ),
          const _Label('Bike'),
          const _PairingCard(),
          const SizedBox(height: AppSpacing.lg),
          const _Label('Show on the meter'),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  secondary: const Icon(Icons.call_rounded),
                  title: const Text('Incoming calls'),
                  subtitle: Text(
                    s.calls && !st.callPermission
                        ? 'Phone permission needed'
                        : 'Caller name, missed calls',
                  ),
                  value: s.calls,
                  onChanged: supported ? _toggleCalls : null,
                ),
                const Divider(),
                SwitchListTile(
                  secondary: const Icon(Icons.chat_bubble_rounded),
                  title: const Text('App notifications'),
                  subtitle: Text(
                    s.notifications && !st.listenerEnabled
                        ? 'Notification access is off — tap to allow'
                        : 'Messages and email from your apps',
                  ),
                  value: s.notifications,
                  onChanged: supported ? _toggleNotifications : null,
                ),
                if (s.notifications) ...[
                  const Divider(),
                  _Sub(
                    icon: Icons.forum_rounded,
                    label: 'Messaging & social',
                    hint: 'WhatsApp, Telegram, SMS, Instagram…',
                    value: s.sns,
                    onChanged: (v) => fwd.update(s.copyWith(sns: v)),
                  ),
                  _Sub(
                    icon: Icons.mail_rounded,
                    label: 'Email',
                    hint: 'Gmail, Outlook…',
                    value: s.email,
                    onChanged: (v) => fwd.update(s.copyWith(email: v)),
                  ),
                  _Sub(
                    icon: Icons.apps_rounded,
                    label: 'Other apps',
                    hint: 'Everything else',
                    value: s.other,
                    onChanged: (v) => fwd.update(s.copyWith(other: v)),
                  ),
                ],
                const Divider(),
                SwitchListTile(
                  secondary: const Icon(Icons.battery_5_bar_rounded),
                  title: const Text('Phone battery, signal & clock'),
                  subtitle: const Text('Keeps the meter clock in sync'),
                  value: s.phoneStatus,
                  onChanged: (v) => fwd.update(s.copyWith(phoneStatus: v)),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          OutlinedButton.icon(
            onPressed: connected ? fwd.sendTest : null,
            icon: const Icon(Icons.send_rounded),
            label: Text(
              connected ? 'Send a test message' : 'Connect the bike to test',
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          const _Label('Recently sent'),
          if (st.recent.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
              child: Text(
                'Nothing yet. Calls and messages show up here as they are '
                'sent to the meter.',
                style: t.bodyMedium,
              ),
            )
          else
            Card(
              child: Column(
                children: [
                  for (final (i, item) in st.recent.indexed) ...[
                    if (i > 0) const Divider(),
                    _RecentTile(
                      item: item,
                      muted: item.packageName != null &&
                          s.mutedApps.contains(item.packageName),
                      onMute: item.packageName == null
                          ? null
                          : () {
                              final m = {...s.mutedApps};
                              m.contains(item.packageName)
                                  ? m.remove(item.packageName)
                                  : m.add(item.packageName!);
                              fwd.update(s.copyWith(mutedApps: m));
                            },
                    ),
                  ],
                ],
              ),
            ),
          const SizedBox(height: AppSpacing.lg),
          const _Note(
            icon: Icons.privacy_tip_outlined,
            text: 'Messages go only from this phone to your bike over '
                'Bluetooth. Nothing is stored or uploaded.',
          ),
        ],
      ),
    );
  }
}

class _Sub extends StatelessWidget {
  const _Sub({
    required this.icon,
    required this.label,
    required this.hint,
    required this.value,
    required this.onChanged,
  });
  final IconData icon;
  final String label;
  final String hint;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => CheckboxListTile(
        contentPadding: const EdgeInsets.only(left: 56, right: 12),
        secondary: Icon(icon, size: 20, color: AppColors.textMid),
        controlAffinity: ListTileControlAffinity.trailing,
        title: Text(label),
        subtitle: Text(hint),
        value: value,
        onChanged: (v) => onChanged(v ?? false),
      );
}

class _RecentTile extends StatelessWidget {
  const _RecentTile({required this.item, required this.muted, this.onMute});
  final ForwardedItem item;
  final bool muted;
  final VoidCallback? onMute;

  @override
  Widget build(BuildContext context) {
    final icon = switch (item.icon) {
      'call' => Icons.call_rounded,
      'missed' => Icons.call_missed_rounded,
      'email' => Icons.mail_rounded,
      'sns' => Icons.forum_rounded,
      _ => Icons.notifications_rounded,
    };
    final when = DateFormat('HH:mm').format(item.at);
    return ListTile(
      leading: Icon(icon),
      title: Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        '$when · ${item.delivered ? 'sent' : 'bike not connected'}'
        '${item.text.isEmpty ? '' : '\n${item.text}'}',
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
      ),
      isThreeLine: item.text.isNotEmpty,
      trailing: onMute == null
          ? null
          : IconButton(
              tooltip: muted ? 'Unmute this app' : 'Mute this app',
              icon: Icon(
                muted
                    ? Icons.notifications_off_rounded
                    : Icons.notifications_none_rounded,
              ),
              onPressed: onMute,
            ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(left: 4, bottom: AppSpacing.sm),
        child: Text(
          text.toUpperCase(),
          style: Theme.of(context).textTheme.labelSmall,
        ),
      );
}

class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.text});
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.lg),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 18, color: AppColors.textLow),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(text, style: Theme.of(context).textTheme.bodySmall),
            ),
          ],
        ),
      );
}

/// The owner's 6-character meter pairing key (needed by the real bike).
class _PairingCard extends ConsumerStatefulWidget {
  const _PairingCard();
  @override
  ConsumerState<_PairingCard> createState() => _PairingCardState();
}

class _PairingCardState extends ConsumerState<_PairingCard> {
  String? _key;

  @override
  void initState() {
    super.initState();
    PairingStore.passKey().then((k) {
      if (mounted) setState(() => _key = k);
    });
  }

  Future<void> _edit() async {
    final ctrl = TextEditingController(text: _key ?? '');
    final v = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Bike pairing key'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Your bike only shows phone messages after the app signs in '
              'with the 6-character pass key from your own bike '
              'registration.',
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: ctrl,
              maxLength: 6,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Pass key'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, ''),
            child: const Text('Clear'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, ctrl.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (v == null) return;
    await PairingStore.setPassKey(v.length == 6 ? v : null);
    if (mounted) setState(() => _key = v.length == 6 ? v : null);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(linkStatusProvider);
    final ctl = ref.read(vehicleLinkProvider.notifier);
    final real = ctl.kind == LinkKind.real;
    final status = switch ((real, _key != null, ctl.meterAuth)) {
      (false, _, _) => 'Not needed for the simulator',
      (true, false, _) => 'Not set — the meter will ignore messages',
      (true, true, MeterAuth.accepted) => 'Set · accepted by the bike',
      (true, true, MeterAuth.refused) => 'Set · refused by the bike — check it',
      _ => 'Set',
    };
    return Card(
      child: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.key_rounded),
            title: const Text('Pairing key'),
            subtitle: Text(status),
            trailing: const Icon(Icons.edit_rounded),
            onTap: _edit,
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.qr_code_scanner_rounded),
            title: const Text('Scan the code on my bike'),
            subtitle: const Text('Reads the bike ID and key, then connects'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () async {
              await context.push('/scan-bike');
              final k = await PairingStore.passKey();
              if (mounted) setState(() => _key = k);
            },
          ),
        ],
      ),
    );
  }
}
