import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../../ble/ble_log.dart';
import '../../ble/telemetry.dart';
import '../../ble/telemetry_map.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../state/providers.dart';

const _mono = TextStyle(
  fontFamily: 'monospace',
  fontSize: 12,
  height: 1.4,
  color: AppColors.textHigh,
);

/// Records what the bike sends so its telemetry can be decoded: frames
/// grouped by message type with changing bytes highlighted, the raw
/// stream, markers ("idle", "rev 6000") and export to a text file.
class BikeLogScreen extends ConsumerStatefulWidget {
  const BikeLogScreen({super.key});

  @override
  ConsumerState<BikeLogScreen> createState() => _BikeLogScreenState();
}

class _BikeLogScreenState extends ConsumerState<BikeLogScreen> {
  final log = BleLog.instance;

  static const _markers = [
    'Ignition on',
    'Engine idle',
    'Rev 3000',
    'Rev 6000',
    'Rev 9000',
    'Riding',
    'Stopped',
    'Engine off',
  ];

  final store = TelemetryMapStore.instance;

  @override
  void initState() {
    super.initState();
    log.addListener(_changed);
    store.addListener(_changed);
  }

  @override
  void dispose() {
    log.removeListener(_changed);
    store.removeListener(_changed);
    super.dispose();
  }

  Future<void> _editMap() async {
    final ctl = TextEditingController(text: store.json ?? '');
    final err = ValueNotifier<String?>(null);
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Decoding map'),
        content: SizedBox(
          width: 520,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Paste the JSON map (same format as Yamaha mapping files: '
                'ServiceID, StartByte, ID, Length, IdBytePosition, StartBit, '
                'Format, FactorTop, FactorBottom, Offset).',
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: ctl,
                maxLines: 10,
                style: _mono,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  hintText: '{ "FormatVersion": 2, "DataGroup": { … } }',
                ),
              ),
              ValueListenableBuilder<String?>(
                valueListenable: err,
                builder: (_, e, __) => e == null
                    ? const SizedBox()
                    : Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          e,
                          style: const TextStyle(color: Colors.redAccent),
                        ),
                      ),
              ),
            ],
          ),
        ),
        actions: [
          if (store.map != null)
            TextButton(
              onPressed: () {
                store.clear();
                Navigator.pop(context);
              },
              child: const Text('Remove map'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              try {
                final n = await store.save(ctl.text.trim());
                if (!context.mounted) return;
                Navigator.pop(context);
                if (!mounted) return;
                ScaffoldMessenger.of(
                  this.context,
                ).showSnackBar(SnackBar(content: Text('Map saved: $n items')));
              } catch (e) {
                err.value = 'Not a valid map: $e';
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _mark(String label) {
    HapticFeedback.mediumImpact();
    log.marker(label);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Marked "$label"'),
          duration: const Duration(seconds: 1),
        ),
      );
  }

  Future<void> _customMark() async {
    final ctl = TextEditingController();
    final label = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Add a marker'),
        content: TextField(
          controller: ctl,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'e.g. 40 km/h in 3rd, fuel 6 bars',
          ),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, ctl.text),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    if (label != null && label.trim().isNotEmpty) _mark(label.trim());
  }

  /// Saves the log and opens the share sheet (WhatsApp, email, Drive…).
  Future<void> _share() async {
    final box = context.findRenderObject() as RenderBox?;
    final f = await log.export();
    final markers = log.entries.where((e) => e.dir == BleDir.marker).length;
    await SharePlus.instance.share(ShareParams(
      files: [XFile(f.path, mimeType: 'text/plain')],
      subject: 'XSR Connect bike data log',
      text: 'XSR Connect bike data log · ${log.entries.length} lines, '
          '$markers markers',
      sharePositionOrigin:
          box == null ? null : box.localToGlobal(Offset.zero) & box.size,
    ));
  }

  Future<void> _export() async {
    final f = await log.export();
    if (!mounted) return;
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Log saved'),
        content: SelectableText(
          '${log.entries.length} lines saved to\n\n${f.path}\n\n'
          'Connect the phone to your computer and it can be copied from '
          "the app's folder.",
        ),
        actions: [
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: f.path));
              Navigator.pop(context);
            },
            child: const Text('Copy path'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final status =
        ref.watch(linkStatusProvider).value ?? LinkStatus.disconnected;
    final t = Theme.of(context).textTheme;
    final stats = log.stats.values.toList()
      ..sort((a, b) => a.key.compareTo(b.key));

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Bike data log'),
          actions: [
            IconButton(
              tooltip: 'Share log (WhatsApp, email…)',
              onPressed: log.entries.isEmpty ? null : _share,
              icon: const Icon(Icons.share_rounded),
            ),
            IconButton(
              tooltip: 'Save log to a file',
              onPressed: log.entries.isEmpty ? null : _export,
              icon: const Icon(Icons.save_alt_rounded),
            ),
            IconButton(
              tooltip: 'Clear',
              onPressed: () => log.clear(),
              icon: const Icon(Icons.delete_outline_rounded),
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Frames'),
              Tab(text: 'Raw'),
            ],
          ),
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.md,
                AppSpacing.lg,
                0,
              ),
              child: Card(
                child: SwitchListTile(
                  title: const Text('Record'),
                  subtitle: Text(
                    '${status.isConnected ? 'Bike connected' : 'Bike not connected'}'
                    ' · ${log.entries.length} lines',
                  ),
                  value: log.recording,
                  onChanged: log.setRecording,
                ),
              ),
            ),
            if (log.entries.isNotEmpty && !log.recording)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, 0),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _share,
                    icon: const Icon(Icons.share_rounded),
                    label: const Text('Share log'),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
              child: Card(
                child: ListTile(
                  leading: const Icon(Icons.translate_rounded),
                  title: const Text('Decoding map'),
                  subtitle: Text(
                    store.map == null
                        ? 'None yet: live values are not decoded'
                        : '${store.map!.items.length} items · '
                              '${_live(ref.watch(telemetryProvider).value)}',
                  ),
                  trailing: const Icon(Icons.edit_rounded),
                  onTap: _editMap,
                ),
              ),
            ),
            SizedBox(
              height: 52,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: AppSpacing.sm,
                ),
                children: [
                  for (final m in _markers) ...[
                    ActionChip(label: Text(m), onPressed: () => _mark(m)),
                    const SizedBox(width: AppSpacing.sm),
                  ],
                  ActionChip(
                    avatar: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Custom'),
                    onPressed: _customMark,
                  ),
                ],
              ),
            ),
            Expanded(
              child: TabBarView(
                children: [
                  stats.isEmpty
                      ? _Empty(t: t, connected: status.isConnected)
                      : ListView(
                          padding: const EdgeInsets.fromLTRB(
                            AppSpacing.lg,
                            0,
                            AppSpacing.lg,
                            AppSpacing.xxl,
                          ),
                          children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: AppSpacing.sm,
                              ),
                              child: Text(
                                'Bright bytes are changing. Tap a frame type '
                                'for the per-byte ranges.',
                                style: t.bodySmall,
                              ),
                            ),
                            for (final s in stats) _FrameCard(stat: s),
                          ],
                        ),
                  _RawList(entries: log.entries),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _live(VehicleTelemetry? t) => t == null
    ? 'no data'
    : '${t.rpm} rpm · ${t.speedKmh.round()} km/h · '
          '${t.coolantTempC.round()}°C';

class _Empty extends StatelessWidget {
  const _Empty({required this.t, required this.connected});
  final TextTheme t;
  final bool connected;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Text(
          connected
              ? 'Nothing received from the bike yet.'
              : 'Connect to your bike, switch Record on, then start the '
                    'engine. Tap a marker whenever you change what the bike '
                    'is doing (idle, revving, riding) and save the log.',
          textAlign: TextAlign.center,
          style: t.bodyMedium,
        ),
      ),
    );
  }
}

class _FrameCard extends StatelessWidget {
  const _FrameCard({required this.stat});
  final BleFrameStat stat;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final f = stat.latest;
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: InkWell(
        borderRadius: AppSpacing.brMd,
        onTap: () => showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          builder: (_) => _FrameDetail(stat: stat),
        ),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(stat.key, style: t.titleMedium),
                  const Spacer(),
                  Text(
                    '${stat.count}× · ${f.length} data bytes',
                    style: t.bodySmall,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: 4,
                runSpacing: 2,
                children: [
                  for (var i = 0; i < f.length; i++)
                    Text(
                      f[i].toRadixString(16).padLeft(2, '0').toUpperCase(),
                      style: _mono.copyWith(
                        color: stat.changes[i] > 0
                            ? Colors.white
                            : AppColors.textLow,
                        fontWeight: stat.changes[i] > 0
                            ? FontWeight.w700
                            : FontWeight.w400,
                        backgroundColor: stat.changes[i] > 0
                            ? const Color(0xFF2A2A2A)
                            : null,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FrameDetail extends StatelessWidget {
  const _FrameDetail({required this.stat});
  final BleFrameStat stat;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    String h(int b) => b.toRadixString(16).padLeft(2, '0').toUpperCase();
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      builder: (context, ctl) => ListView(
        controller: ctl,
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Text('Frame ${stat.key}', style: t.titleLarge),
          Text('${stat.count} received', style: t.bodySmall),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Byte 1 is the first data byte after the length, as in '
            "Yamaha's mapping (IdBytePosition).",
            style: t.bodySmall,
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              for (final c in ['Byte', 'Now', 'Min', 'Max', 'Changes'])
                Expanded(child: Text(c, style: t.labelSmall)),
            ],
          ),
          const Divider(),
          for (var i = 0; i < stat.latest.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  Expanded(child: Text('${i + 1}', style: _mono)),
                  Expanded(
                    child: Text(
                      '${h(stat.latest[i])} (${stat.latest[i]})',
                      style: _mono,
                    ),
                  ),
                  Expanded(child: Text(h(stat.lo[i]), style: _mono)),
                  Expanded(child: Text(h(stat.hi[i]), style: _mono)),
                  Expanded(
                    child: Text(
                      '${stat.changes[i]}',
                      style: _mono.copyWith(
                        color: stat.changes[i] > 0
                            ? Colors.white
                            : AppColors.textLow,
                      ),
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

class _RawList extends StatelessWidget {
  const _RawList({required this.entries});
  final List<BleLogEntry> entries;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    if (entries.isEmpty) {
      return Center(
        child: Text('Switch Record on to capture frames.', style: t.bodyMedium),
      );
    }
    final fmt = DateFormat('HH:mm:ss.SSS');
    final n = entries.length;
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        0,
        AppSpacing.lg,
        AppSpacing.xxl,
      ),
      itemCount: n > 500 ? 500 : n,
      itemBuilder: (context, i) {
        final e = entries[n - 1 - i];
        final (tag, color) = switch (e.dir) {
          BleDir.inbound => ('IN ', Colors.white),
          BleDir.outbound => ('OUT', AppColors.textLow),
          BleDir.event => ('EVT', AppColors.textMid),
          BleDir.marker => ('★  ', Colors.white),
        };
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Text(
            '${fmt.format(e.time)} $tag ${e.note ?? e.hex}',
            style: _mono.copyWith(
              color: color,
              fontWeight: e.dir == BleDir.marker
                  ? FontWeight.w700
                  : FontWeight.w400,
            ),
          ),
        );
      },
    );
  }
}
