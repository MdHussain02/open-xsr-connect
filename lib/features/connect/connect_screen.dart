import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../ble/bike_label.dart';
import '../../ble/telemetry.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/link_icon.dart';
import '../../features/splash/brand_mark.dart';
import '../../phone/pairing_store.dart';
import '../../state/providers.dart';
import '../tour/tour_screen.dart';

class ConnectScreen extends ConsumerStatefulWidget {
  const ConnectScreen({super.key});

  @override
  ConsumerState<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends ConsumerState<ConnectScreen> {
  /// Null while the permission question is open.
  bool? _allowed;

  @override
  void initState() {
    super.initState();
    _askPermission();
  }

  Future<void> _askPermission() async {
    final p = await [
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
      Permission.locationWhenInUse,
    ].request();
    if (!mounted) return;
    setState(
      () => _allowed =
          (p[Permission.bluetoothScan]?.isGranted ?? false) &&
          (p[Permission.bluetoothConnect]?.isGranted ?? false),
    );
  }

  Future<void> _allow() async {
    // Android stops asking after two refusals; only its settings help then.
    if (await Permission.bluetoothScan.isPermanentlyDenied ||
        await Permission.bluetoothConnect.isPermanentlyDenied) {
      await openAppSettings();
      return;
    }
    await _askPermission();
  }

  @override
  Widget build(BuildContext context) {
    final link = ref.watch(vehicleLinkProvider);
    final status = ref.watch(linkStatusProvider).value ?? link.currentStatus;
    // Searching drops the current connection, so only search without one.
    final linked =
        status.isConnected ||
        status == LinkStatus.connecting ||
        status == LinkStatus.negotiating;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Connect'),
        actions: [
          TextButton(
            onPressed: () =>
                context.push('/tour', extra: TourScreen.connectPage),
            child: const Text('How to connect'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          if (linked)
            Card(
              child: ListTile(
                contentPadding: const EdgeInsets.all(AppSpacing.lg),
                leading: LinkIcon(status: status, size: 22),
                title: Text(link.connectedName ?? 'Your bike'),
                subtitle: Text(
                  status.isConnected ? 'Connected' : 'Connecting…',
                ),
                trailing: TextButton(
                  onPressed: link.disconnect,
                  child: Text(status.isConnected ? 'Disconnect' : 'Cancel'),
                ),
              ),
            )
          else ...[
            FilledButton.icon(
              onPressed: () => context.push('/scan-bike'),
              icon: const Icon(Icons.qr_code_scanner_rounded),
              label: const Text('Scan the code on my bike'),
            ),
            const SizedBox(height: AppSpacing.xl),
            Text(
              'Nearby bikes',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: AppSpacing.sm),
            if (_allowed == true)
              const _ScanList()
            else if (_allowed == false) ...[
              const _Hint(
                'The app needs Bluetooth permission to find your bike.',
              ),
              const SizedBox(height: AppSpacing.md),
              OutlinedButton(
                onPressed: _allow,
                child: const Text('Allow Bluetooth'),
              ),
            ],
          ],
          const SizedBox(height: AppSpacing.xl),
          const _CompatFooter(),
        ],
      ),
    );
  }
}

class _ScanList extends ConsumerWidget {
  const _ScanList();

  Future<void> _connectTo(
      BuildContext context, WidgetRef ref, DiscoveredVehicle v) async {
    final hasKey = await PairingStore.passKey() != null;
    if (!context.mounted) return;
    if (hasKey) {
      await ref.read(vehicleLinkProvider).connect(v);
      return;
    }
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Pair ${v.name}',
                  style: Theme.of(c).textTheme.titleLarge),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'This bike needs the pairing code from the QR label on the '
                'device under the seat (the same code used in the Yamaha app).',
                style: Theme.of(c).textTheme.bodySmall,
              ),
              const SizedBox(height: AppSpacing.lg),
              ListTile(
                leading: const Icon(Icons.qr_code_scanner_rounded),
                title: const Text('Scan QR code'),
                onTap: () => Navigator.pop(c, 'scan'),
              ),
              ListTile(
                leading: const Icon(Icons.edit_rounded),
                title: const Text('Enter code manually'),
                onTap: () => Navigator.pop(c, 'manual'),
              ),
              ListTile(
                leading: const Icon(Icons.bluetooth_rounded),
                title: const Text('Connect without code'),
                subtitle: const Text('May not work for new pairing'),
                onTap: () => Navigator.pop(c, 'connect'),
              ),
            ],
          ),
        ),
      ),
    );
    if (!context.mounted || action == null) return;
    if (action == 'scan') {
      context.push('/scan-bike');
      return;
    }
    if (action == 'manual') {
      final name = v.name;
      final initial = (name.startsWith('YCCU_') || name.startsWith('YSCCU_'))
          ? name.substring(name.length - 14)
          : null;
      final label = await showModalBottomSheet<BikeLabel>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        builder: (_) => _ManualPairSheet(initialCcuid: initial),
      );
      if (label == null) return;
      await PairingStore.saveLabel(
          ccuid: label.ccuid, passKey: label.passKey, vin: label.vin);
      if (!context.mounted) return;
      await ref.read(vehicleLinkProvider).connect(v);
      return;
    }
    await ref.read(vehicleLinkProvider).connect(v);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scan = ref.watch(scanProvider);

    return scan.when(
      loading: () => const _Hint(
        'Searching… Turn the ignition on and stand next to the bike.',
      ),
      error: (_, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _Hint(
            'The search didn\'t start. Turn on Bluetooth and Location, then '
            'search again.',
            error: true,
          ),
          const SizedBox(height: AppSpacing.md),
          OutlinedButton(
            onPressed: () => ref.invalidate(scanProvider),
            child: const Text('Search again'),
          ),
        ],
      ),
      data: (vehicles) {
        if (vehicles.isEmpty) {
          return const _Hint(
            'No vehicles found yet. Make sure the bike is '
            'powered on and in range.',
          );
        }
        return Column(
          children: [
            for (final v in vehicles)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.md),
                child: Card(
                  child: ListTile(
                    shape: const RoundedRectangleBorder(
                      borderRadius: AppSpacing.brXl,
                    ),
                    leading: const Icon(
                      Icons.two_wheeler_rounded,
                      color: AppColors.accent,
                    ),
                    title: Text(v.name),
                    subtitle: Text('${v.rssi} dBm · ${v.signalBars}/4 bars'),
                    trailing: FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(96, 40),
                      ),
                      onPressed: () => _connectTo(context, ref, v),
                      child: const Text('Connect'),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _CompatFooter extends StatelessWidget {
  const _CompatFooter();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        children: [
          const BrandMark(size: 40),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Works with Yamaha motorcycles',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: AppColors.textMid),
          ),
          const SizedBox(height: 2),
          Text(
            'Independent app · personal use · not affiliated with Yamaha',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: AppColors.textLow, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint(this.text, {this.error = false});
  final String text;
  final bool error;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: AppSpacing.brXl,
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.bodyMedium
            ?.copyWith(color: error ? AppColors.danger : AppColors.textMid),
      ),
    );
  }
}

class _ManualPairSheet extends StatefulWidget {
  const _ManualPairSheet({this.initialCcuid});
  final String? initialCcuid;
  @override
  State<_ManualPairSheet> createState() => _ManualPairSheetState();
}

class _ManualPairSheetState extends State<_ManualPairSheet> {
  late final TextEditingController _ccuid;
  final _key = TextEditingController();
  final _vin = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    _ccuid = TextEditingController(text: widget.initialCcuid ?? '');
  }

  @override
  void dispose() {
    _ccuid.dispose();
    _key.dispose();
    _vin.dispose();
    super.dispose();
  }

  void _submit() {
    final ccuid = _ccuid.text.trim().toUpperCase();
    final key = _key.text.trim();
    final vin = _vin.text.trim().toUpperCase();
    final ccuidOk =
        RegExp(r'^(0000|0008|0020)[0-9A-Z]{10}$').hasMatch(ccuid);
    final keyOk = RegExp(r'^[0-9A-Za-z]{6}$').hasMatch(key);
    final vinOk = vin.isEmpty ||
        (RegExp(r'^[A-HJ-NPR-Z0-9]{17}$').hasMatch(vin) &&
            RegExp('[A-Z]').hasMatch(vin));
    if (!ccuidOk) {
      setState(() => _error =
          'CCU ID must be 14 characters (starts with 0000, 0008 or 0020).');
      return;
    }
    if (!keyOk) {
      setState(() => _error = 'Pairing key must be exactly 6 characters.');
      return;
    }
    if (!vinOk) {
      setState(() => _error = 'VIN must be 17 characters (letters and numbers).');
      return;
    }
    Navigator.pop(
      context,
      BikeLabel(
        ccuid: ccuid,
        passKey: key,
        vin: vin.isEmpty ? null : vin,
        raw: 'manual',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(
          AppSpacing.lg, AppSpacing.lg, AppSpacing.lg, AppSpacing.lg + bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Enter bike details',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'From the QR label on the device under the seat '
              '(same code used in the Yamaha app).',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.lg),
            TextField(
              controller: _ccuid,
              textCapitalization: TextCapitalization.characters,
              autocorrect: false,
              maxLength: 14,
              decoration: const InputDecoration(
                labelText: 'CCU ID (14 characters)',
                hintText: 'e.g. 00080123456789',
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: _key,
              autocorrect: false,
              maxLength: 6,
              decoration: const InputDecoration(
                labelText: 'Pairing key (6 characters)',
                hintText: 'From the QR label',
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: _vin,
              textCapitalization: TextCapitalization.characters,
              autocorrect: false,
              maxLength: 17,
              decoration: const InputDecoration(
                labelText: 'VIN (optional)',
                hintText: '17-character frame number',
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(_error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
            const SizedBox(height: AppSpacing.lg),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _submit,
                child: const Text('Save & connect'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
