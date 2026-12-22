import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../ble/telemetry.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/link_icon.dart';
import '../dashboard/widgets/ignition.dart';
import '../dashboard/widgets/ride_console.dart';
import 'tour_store.dart';

/// A short tour: what the dashboard shows, how to connect the bike, and what
/// to use on a ride. Opens on the first launch and from Settings.
class TourScreen extends StatefulWidget {
  const TourScreen({
    super.key,
    this.initialPage = 0,
    this.hero = const Ignition(once: false, builder: _console),
  });

  final int initialPage;

  /// The picture on the first page.
  final Widget hero;

  static Widget _console(BuildContext context, Animation<double> intro) =>
      RideConsole(
        tele: VehicleTelemetry.zero,
        status: LinkStatus.connected,
        intro: intro,
      );

  /// The page that explains connecting.
  static const connectPage = 2;

  @override
  State<TourScreen> createState() => _TourScreenState();
}

class _TourScreenState extends State<TourScreen> {
  static const _count = 4;
  late final _pages = PageController(initialPage: widget.initialPage);
  late int _page = widget.initialPage;

  bool get _last => _page == _count - 1;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _next() {
    if (MediaQuery.disableAnimationsOf(context)) {
      _pages.jumpToPage(_page + 1);
    } else {
      _pages.nextPage(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    }
  }

  Future<void> _close() async {
    await TourStore.markSeen();
    if (!mounted) return;
    context.canPop() ? context.pop() : context.go('/dashboard');
  }

  Future<void> _scan() async {
    await TourStore.markSeen();
    if (!mounted) return;
    // On success the scan screen opens the dashboard itself.
    await context.push('/scan-bike');
    if (mounted) await _close();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                child: Visibility.maintain(
                  visible: !_last,
                  child: TextButton(
                    onPressed: _close,
                    child: const Text('Skip tour'),
                  ),
                ),
              ),
            ),
            Expanded(
              child: PageView(
                controller: _pages,
                onPageChanged: (p) => setState(() => _page = p),
                children: [
                  _Page(
                    picture: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 320),
                      child: widget.hero,
                    ),
                    title: 'Your bike, on your phone',
                    body: const [
                      Text(
                        'The glowing arc shows engine revs and turns red when '
                        'it\'s time to shift. Your trip, odometer and '
                        'temperatures sit below it.',
                      ),
                    ],
                  ),
                  const _Page(
                    picture: _CodePicture(),
                    title: 'Find the code under the seat',
                    body: [
                      Text(
                        'Lift the seat and look for the QR label on the '
                        'Yamaha device. It\'s the same code the Yamaha app '
                        'uses.',
                      ),
                      Text(
                        'The code is saved only on this phone. If it won\'t '
                        'scan, you can type it in.',
                      ),
                    ],
                  ),
                  const _Page(
                    picture: _LinkStates(),
                    title: 'Connect in three steps',
                    body: [
                      _Step(
                        1,
                        'Turn the ignition on and stay next to the bike.',
                      ),
                      _Step(
                        2,
                        'Tap Connect bike, then scan the code on your bike.',
                      ),
                      _Step(
                        3,
                        'Allow Bluetooth, and accept if your phone asks to '
                        'pair.',
                      ),
                      Text(
                        'Next time, the app connects by itself. To have the '
                        'dashboard open too, go to Settings, then Connect '
                        'automatically.',
                      ),
                    ],
                  ),
                  const _Page(
                    title: 'Ready to ride',
                    body: [
                      _Feature(
                        Icons.fiber_manual_record_rounded,
                        'Record a ride',
                        'Tap Record ride on the dashboard to save your route, '
                            'time and distance.',
                      ),
                      _Feature(
                        Icons.screen_rotation_rounded,
                        'Turn your phone sideways',
                        'You get a full-screen view for the handlebar mount.',
                      ),
                      _Feature(
                        Icons.notifications_active_rounded,
                        'See calls on the bike\'s meter',
                        'Choose what to send in Settings, under Meter '
                            'notifications.',
                      ),
                      _Feature(
                        Icons.folder_rounded,
                        'Bike data saves itself',
                        'Look in Downloads, in the XSR Logger folder.',
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
              child: _last
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        FilledButton.icon(
                          onPressed: _scan,
                          icon: const Icon(Icons.qr_code_scanner_rounded),
                          label: const Text('Scan the code on my bike'),
                        ),
                        const SizedBox(height: 4),
                        TextButton(
                          onPressed: _close,
                          child: const Text('Go to dashboard'),
                        ),
                      ],
                    )
                  : Row(
                      children: [
                        Semantics(
                          label: 'Page ${_page + 1} of $_count',
                          child: Row(
                            children: [
                              for (var i = 0; i < _count; i++)
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 200),
                                  width: i == _page ? 26 : 8,
                                  height: 8,
                                  margin: const EdgeInsets.only(right: 8),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(4),
                                    color: i == _page
                                        ? AppColors.textHigh
                                        : AppColors.surfaceLine,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const Spacer(),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(120, 52),
                          ),
                          onPressed: _next,
                          child: const Text('Next'),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Page extends StatelessWidget {
  const _Page({this.picture, required this.title, required this.body});
  final Widget? picture;
  final String title;
  final List<Widget> body;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (picture != null) ...[
                Center(child: picture),
                const SizedBox(height: 40),
              ],
              Text(title, style: t.titleLarge?.copyWith(fontSize: 26)),
              const SizedBox(height: 16),
              DefaultTextStyle.merge(
                style: t.bodyLarge?.copyWith(
                  color: AppColors.textMid,
                  height: 1.5,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final (i, w) in body.indexed) ...[
                      if (i > 0) const SizedBox(height: 14),
                      w,
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The scanner's frame around a code, as the rider will see it.
class _CodePicture extends StatelessWidget {
  const _CodePicture();

  @override
  Widget build(BuildContext context) => Container(
    width: 260,
    height: 170,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      border: Border.all(color: AppColors.textHigh, width: 2),
      borderRadius: BorderRadius.circular(18),
    ),
    child: Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
      ),
      child: const Icon(Icons.qr_code_2_rounded, size: 96, color: Colors.black),
    ),
  );
}

/// What the dashboard's link icon looks like in each state.
class _LinkStates extends StatelessWidget {
  const _LinkStates();

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (final (status, name) in const [
        (LinkStatus.disconnected, 'Not connected'),
        (LinkStatus.connecting, 'Connecting'),
        (LinkStatus.connected, 'Connected'),
      ])
        Expanded(
          child: Column(
            children: [
              ExcludeSemantics(child: LinkIcon(status: status, size: 34)),
              const SizedBox(height: 14),
              Text(
                name,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ],
          ),
        ),
    ],
  );
}

class _Step extends StatelessWidget {
  const _Step(this.number, this.text);
  final int number;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SizedBox(
        width: 28,
        child: Text(
          '$number',
          style: const TextStyle(
            color: AppColors.textHigh,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      Expanded(child: Text(text)),
    ],
  );
}

class _Feature extends StatelessWidget {
  const _Feature(this.icon, this.title, this.text);
  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 24, color: AppColors.textHigh),
        ),
        const SizedBox(width: 18),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 2),
              Text(text),
            ],
          ),
        ),
      ],
    ),
  );
}
