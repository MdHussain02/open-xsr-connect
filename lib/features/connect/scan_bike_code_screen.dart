import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../ble/bike_label.dart';
import '../../ble/motocon_codec.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../phone/pairing_store.dart';
import '../../state/providers.dart';

/// Scans the barcode / QR code on the bike's label, saves the bike id and
/// pairing key it contains, then finds that bike and connects.
class ScanBikeCodeScreen extends ConsumerStatefulWidget {
  const ScanBikeCodeScreen({super.key});

  @override
  ConsumerState<ScanBikeCodeScreen> createState() => _ScanBikeCodeScreenState();
}

enum _Stage { scanning, result, connecting, failed }

class _ScanBikeCodeScreenState extends ConsumerState<ScanBikeCodeScreen> {
  final _camera = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
    formats: const [BarcodeFormat.all],
  );
  _Stage _stage = _Stage.scanning;
  BikeLabel? _label;
  String? _error;

  @override
  void dispose() {
    _camera.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_stage != _Stage.scanning) return;
    final value = capture.barcodes
        .map((b) => b.rawValue)
        .whereType<String>()
        .firstWhere((v) => v.trim().isNotEmpty, orElse: () => '');
    if (value.isEmpty) return;
    HapticFeedback.mediumImpact();
    _camera.stop();
    setState(() {
      _label = BikeLabel.parse(value);
      _stage = _Stage.result;
    });
  }

  void _rescan() {
    setState(() {
      _label = null;
      _error = null;
      _stage = _Stage.scanning;
    });
    _camera.start();
  }

  Future<void> _openManualEntry() async {
    _camera.stop();
    final result = await showModalBottomSheet<BikeLabel>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (c) => const _ManualEntrySheet(),
    );
    if (!mounted) return;
    if (result == null) {
      _camera.start();
      return;
    }
    setState(() {
      _label = result;
      _stage = _Stage.result;
    });
  }

  Future<void> _saveAndConnect({bool rawAsKey = false}) async {
    final l = _label!;
    final key = rawAsKey ? l.raw.trim() : l.passKey;
    await PairingStore.saveLabel(ccuid: l.ccuid, passKey: key, vin: l.vin);
    setState(() => _stage = _Stage.connecting);

    final perms = await [
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
      Permission.locationWhenInUse,
    ].request();
    if (perms[Permission.bluetoothConnect]?.isGranted == false) {
      return _fail('Bluetooth permission is needed to connect to the bike.');
    }

    final ccuid = l.ccuid ?? await PairingStore.bikeCcuid();
    final name = await ref
        .read(vehicleLinkProvider.notifier)
        .connectToBike(ccuid: ccuid);
    if (!mounted) return;
    if (name == null) {
      return _fail(ccuid == null
          ? 'Couldn\'t pick a bike: none, or more than one, is in range. '
              'Turn the ignition on and stay close, then try again.'
          : 'Your bike didn\'t show up. Turn the ignition on, stay close and '
              'try again.');
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Connecting to $name')),
    );
    context.go('/dashboard');
  }

  void _fail(String msg) {
    if (!mounted) return;
    setState(() {
      _error = msg;
      _stage = _Stage.failed;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text('Scan bike code'),
        backgroundColor: Colors.black,
        actions: [
          if (_stage == _Stage.scanning)
            IconButton(
              tooltip: 'Torch',
              icon: const Icon(Icons.flashlight_on_rounded),
              onPressed: _camera.toggleTorch,
            ),
        ],
      ),
      body: _stage == _Stage.scanning ? _viewfinder() : _resultPanel(),
    );
  }

  Widget _viewfinder() {
    return Stack(
      fit: StackFit.expand,
      children: [
        MobileScanner(
          controller: _camera,
          onDetect: _onDetect,
          errorBuilder: (context, error) => Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Text(
                error.errorCode == MobileScannerErrorCode.permissionDenied
                    ? 'Camera permission is needed to scan the code.'
                    : 'Camera unavailable: ${error.errorCode.name}',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
        IgnorePointer(
          child: Center(
            child: Container(
              width: 300,
              height: 170,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.white, width: 2),
                borderRadius: BorderRadius.circular(18),
              ),
            ),
          ),
        ),
        Positioned(
          left: 24,
          right: 24,
          bottom: 32 + MediaQuery.paddingOf(context).bottom,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Point at the QR/barcode on the device under the seat.\n'
                'Hold steady about a hand\'s width away.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white, fontSize: 15, height: 1.4),
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white70),
                ),
                onPressed: _openManualEntry,
                icon: const Icon(Icons.edit_rounded),
                label: const Text('Enter code manually'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _resultPanel() {
    final l = _label!;
    final t = Theme.of(context).textTheme;
    final gen = switch (l.generation) {
      CcuGeneration.sccu1 => 'Gen 1 meter',
      CcuGeneration.sccu2 => 'Gen 2 meter',
      CcuGeneration.sccu2ev => 'Gen 2 EV meter',
      CcuGeneration.unknown => null,
    };
    final sixChars = RegExp(r'^[0-9A-Za-z]{6}$').hasMatch(l.raw.trim());

    return ListView(
      padding: EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.lg, AppSpacing.lg,
          AppSpacing.lg + MediaQuery.paddingOf(context).bottom),
      children: [
        Text(l.isEmpty ? 'Code not recognised' : 'Found on your bike',
            style: t.titleLarge),
        const SizedBox(height: AppSpacing.sm),
        Text(l.shape, style: t.bodySmall),
        const SizedBox(height: AppSpacing.lg),
        Card(
          child: Column(
            children: [
              _Row(
                icon: Icons.memory_rounded,
                label: 'Bike ID (CCU)',
                value: l.ccuid == null
                    ? 'Not in this code'
                    : '${_mask(l.ccuid!)}${gen == null ? '' : ' · $gen'}',
                ok: l.ccuid != null,
              ),
              const Divider(),
              _Row(
                icon: Icons.key_rounded,
                label: 'Pairing key',
                value: l.passKey == null ? 'Not in this code' : '•••••• (kept only on this phone)',
                ok: l.passKey != null,
              ),
              const Divider(),
              _Row(
                icon: Icons.tag_rounded,
                label: 'Frame number (VIN)',
                value: l.vin == null ? 'Not in this code' : _mask(l.vin!),
                ok: l.vin != null,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        if (l.ccuid == null && l.passKey == null && l.vin != null)
          const _Hint(
            'This is the frame number. It can\'t connect the app on its own; '
            'look for a second label with the bike ID or pairing key. You can '
            'still connect if your bike is the only one nearby.',
          ),
        if (l.isEmpty && !sixChars)
          const _Hint(
            'This doesn\'t look like a bike ID, pairing key or frame number. '
            'Tell Claude the shape shown above (not the code itself) and the '
            'app can learn this label format.',
          ),
        if (_stage == _Stage.failed && _error != null)
          _Hint(_error!, error: true),
        const SizedBox(height: AppSpacing.md),
        if (_stage == _Stage.connecting)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(AppSpacing.lg),
              child: Column(
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: AppSpacing.md),
                  Text('Looking for your bike…'),
                ],
              ),
            ),
          )
        else ...[
          if (l.isEmpty && sixChars)
            FilledButton.icon(
              onPressed: () => _saveAndConnect(rawAsKey: true),
              icon: const Icon(Icons.key_rounded),
              label: const Text('Use as pairing key & connect'),
            )
          else
            FilledButton.icon(
              onPressed: l.isEmpty ? null : _saveAndConnect,
              icon: const Icon(Icons.bluetooth_connected_rounded),
              label: Text(_stage == _Stage.failed
                  ? 'Try connecting again'
                  : 'Save & connect'),
            ),
          const SizedBox(height: AppSpacing.sm),
          OutlinedButton.icon(
            onPressed: _rescan,
            icon: const Icon(Icons.qr_code_scanner_rounded),
            label: const Text('Scan another code'),
          ),
          TextButton.icon(
            onPressed: _openManualEntry,
            icon: const Icon(Icons.edit_rounded),
            label: const Text('Enter details manually'),
          ),
        ],
      ],
    );
  }

  static String _mask(String s) => s.length <= 4
      ? s
      : '${s.substring(0, 4)}${'•' * (s.length - 8).clamp(0, 99)}${s.substring(s.length - 4)}';
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.label,
    required this.value,
    required this.ok,
  });
  final IconData icon;
  final String label;
  final String value;
  final bool ok;

  @override
  Widget build(BuildContext context) => ListTile(
        leading: Icon(icon, color: ok ? AppColors.textHigh : AppColors.textLow),
        title: Text(label),
        subtitle: Text(value),
        trailing: Icon(
          ok ? Icons.check_circle_rounded : Icons.remove_circle_outline_rounded,
          color: ok ? AppColors.success : AppColors.textLow,
        ),
      );
}

class _Hint extends StatelessWidget {
  const _Hint(this.text, {this.error = false});
  final String text;
  final bool error;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.md),
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: (error ? AppColors.danger : AppColors.warning)
                .withValues(alpha: 0.10),
            borderRadius: AppSpacing.brMd,
          ),
          child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
        ),
      );
}

class _ManualEntrySheet extends StatefulWidget {
  const _ManualEntrySheet();
  @override
  State<_ManualEntrySheet> createState() => _ManualEntrySheetState();
}

class _ManualEntrySheetState extends State<_ManualEntrySheet> {
  final _ccuid = TextEditingController();
  final _key = TextEditingController();
  final _vin = TextEditingController();
  String? _error;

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
              'Find these on the QR label on the device under the seat '
              '(the same code used in the Yamaha app).',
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
                child: const Text('Save & continue'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
