import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../tour/tour_store.dart';

/// Animated launch splash built from the logo's two layers
/// (assets/brand/logo_emblem.png + logo_banner.png).
///
/// The first frame matches the static native splash (full logo, ~160dp,
/// centred), so the hand-off from the OS splash is seamless. Then:
///   1. the emblem spins a full turn with a soft glow, while the XSR banner
///      snaps shut and re-opens from the centre with a slight overshoot;
///   2. the logo grows and lifts; a light sweep runs across it;
///   3. the "Revs Your Heart" lettering writes on underneath;
///   4. the engine-rev sound plays, timed to finish as the splash ends;
///   5. everything fades out into the dashboard.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  // Logo geometry (px within the 815×619 mark), from the source image.
  static const double _markW = 815, _markH = 619;
  static const Rect _emblem = Rect.fromLTWH(256, 0, 303, 297);
  static const Rect _banner = Rect.fromLTWH(0, 319, 815, 300);

  /// Total time the splash is on screen.
  static const int _totalMs = 5000;

  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: _totalMs),
  );

  /// A phase from [startMs] to [endMs] on the splash timeline.
  Animation<double> _iv(
    int startMs,
    int endMs, [
    Curve curve = Curves.linear,
  ]) => CurvedAnimation(
    parent: _c,
    curve: Interval(startMs / _totalMs, endMs / _totalMs, curve: curve),
  );

  // Intro plays in ~2.6s; the finished logo + name then holds until the
  // fade-out over the last 300ms.
  late final _spin = _iv(260, 1340, Curves.easeInOutCubic);
  late final _bannerClose = _iv(260, 640, Curves.easeInCubic);
  late final _bannerOpen = _iv(770, 1410, Curves.easeOutBack);
  late final _grow = _iv(1280, 1920, Curves.easeOutCubic);
  late final _shine = _iv(1600, 2300, Curves.easeInOut);
  late final _word = _iv(_wordStartMs, 2620, Curves.easeOutCubic);
  late final _exit = _iv(4700, 5000, Curves.easeIn);

  static const taglineAsset = 'assets/brand/tagline_ryh.png';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Decode the tagline artwork up front so it's ready when it writes on.
    precacheImage(const AssetImage(taglineAsset), context);
  }

  // Motorcycle pass-by (assets/audio/pass_by.mp3, 3.07s). Its loudest
  // moment — the bike passing — is 825ms into the clip; start it so that
  // moment lands exactly as "Revs Your Heart" begins to write on (_word).
  static const _revAsset = 'audio/pass_by.mp3';
  static const int _revPeakMs = 825;
  static const int _wordStartMs = 1860;
  static const int _revStartMs = _wordStartMs - _revPeakMs; // 1035ms

  final AudioPlayer _rev = AudioPlayer();
  Timer? _revTimer;
  bool _revStarted = false;

  @override
  void initState() {
    super.initState();
    _c.addStatusListener((s) {
      if (s == AnimationStatus.completed) _leave();
    });
    // The app may be running without a screen, waiting for the bike: no
    // opening, and above all no sound, until someone is looking.
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      _play();
    } else {
      _shown = AppLifecycleListener(onResume: _play);
    }
  }

  AppLifecycleListener? _shown;

  void _play() {
    _shown?.dispose();
    _shown = null;
    _c.forward();
    _prepareRev();
  }

  /// On to the dashboard, or the app tour on the first launch.
  Future<void> _leave() async {
    final seen = await TourStore.seen();
    if (mounted) context.go(seen ? '/dashboard' : '/tour');
  }

  Future<void> _prepareRev() async {
    try {
      // Briefly lower (don't stop) any music the rider is already playing.
      await _rev.setAudioContext(
        AudioContextConfig(focus: AudioContextConfigFocus.duckOthers).build(),
      );
      await _rev.setReleaseMode(ReleaseMode.release);
      await _rev.setSource(AssetSource(_revAsset)); // preload
    } catch (e) {
      debugPrint('Splash rev sound unavailable: $e');
      return;
    }
    if (!mounted) return;
    // Schedule against the animation's clock, not from now: loading the
    // file takes a moment and must not push the sound out of sync.
    final elapsedMs = (_c.value * _totalMs).round();
    final waitMs = _revStartMs - elapsedMs;
    void play() {
      _revStarted = true;
      _rev.resume().catchError((Object e) {
        debugPrint('Splash rev sound failed to play: $e');
      });
    }

    if (waitMs > 0) {
      _revTimer = Timer(Duration(milliseconds: waitMs), play);
    } else if (-waitMs < _revPeakMs) {
      // Loaded late: jump into the clip so the peak still hits the tagline.
      await _rev.seek(Duration(milliseconds: -waitMs));
      play();
    }
  }

  @override
  void dispose() {
    _shown?.dispose();
    _revTimer?.cancel();
    if (_revStarted) {
      // Let the last few ms of the rev ring out past the hand-off.
      _rev.onPlayerComplete.first.then((_) => _rev.dispose());
    } else {
      _rev.dispose();
    }
    _c.dispose();
    super.dispose();
  }

  double get _bannerWipe => _c.value < 700 / _totalMs
      ? 1 - _bannerClose.value
      : _bannerOpen.value.clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final w = lerpDouble(160, 230, _grow.value)!;
          final s = w / _markW; // px → dp
          final h = _markH * s;
          final spinPulse = math.sin(math.pi * _spin.value);

          final logo = SizedBox(
            width: w,
            height: h,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // Soft glow behind the emblem while it spins.
                Positioned(
                  left: _emblem.center.dx * s - w * 0.45,
                  top: _emblem.center.dy * s - w * 0.45,
                  width: w * 0.9,
                  height: w * 0.9,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            Colors.white.withValues(alpha: 0.22 * spinPulse),
                            Colors.white.withValues(alpha: 0),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: _emblem.left * s,
                  top: _emblem.top * s,
                  width: _emblem.width * s,
                  height: _emblem.height * s,
                  child: Transform.rotate(
                    angle: 2 * math.pi * _spin.value,
                    child: Transform.scale(
                      scale: 1 + 0.12 * spinPulse,
                      child: Image.asset(
                        'assets/brand/logo_emblem.png',
                        filterQuality: FilterQuality.medium,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: _banner.left * s,
                  top: _banner.top * s,
                  width: _banner.width * s,
                  height: _banner.height * s,
                  child: ClipRect(
                    clipper: _CenterWipe(_bannerWipe),
                    child: Image.asset(
                      'assets/brand/logo_banner.png',
                      filterQuality: FilterQuality.medium,
                    ),
                  ),
                ),
              ],
            ),
          );

          return Opacity(
            opacity: 1 - _exit.value,
            child: Transform.scale(
              scale: 1 + 0.04 * _exit.value,
              child: Stack(
                children: [
                  Center(
                    child: Transform.translate(
                      offset: Offset(0, -26 * _grow.value),
                      child: _Shine(progress: _shine.value, child: logo),
                    ),
                  ),
                  Center(
                    child: Transform.translate(
                      offset: Offset(0, 118 + (1 - _word.value) * 10),
                      child: Opacity(
                        opacity: _word.value,
                        child: _Wordmark(t: _word.value),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Clips to a horizontally centred band [factor] × the full width.
class _CenterWipe extends CustomClipper<Rect> {
  _CenterWipe(this.factor);
  final double factor;

  @override
  Rect getClip(Size size) => Rect.fromCenter(
    center: size.center(Offset.zero),
    width: size.width * factor,
    height: size.height,
  );

  @override
  bool shouldReclip(_CenterWipe old) => old.factor != factor;
}

/// A diagonal light band that sweeps across [child] as [progress] goes 0→1.
/// Outside the sweep the child renders untouched (pure white).
class _Shine extends StatelessWidget {
  const _Shine({required this.progress, required this.child});
  final double progress;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (progress <= 0 || progress >= 1) return child;
    final p = -0.3 + 1.6 * progress; // band centre travels past both edges
    const dim = Color(0xFFB8B8B8);
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (rect) => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: const [dim, dim, Colors.white, dim, dim],
        stops: [
          0,
          (p - 0.18).clamp(0.0, 1.0),
          p.clamp(0.0, 1.0),
          (p + 0.18).clamp(0.0, 1.0),
          1,
        ],
      ).createShader(rect),
      child: child,
    );
  }
}

class _Wordmark extends StatelessWidget {
  const _Wordmark({required this.t});
  final double t;

  @override
  Widget build(BuildContext context) {
    // The "Revs Your Heart" lettering (with its own underline swoosh) as
    // artwork, revealed left→right as if being written.
    return ClipRect(
      clipper: _LeftWipe(t),
      child: Image.asset(
        _SplashScreenState.taglineAsset,
        width: 270,
        filterQuality: FilterQuality.medium,
      ),
    );
  }
}

/// Clips to the left [factor] × width (a left-to-right "write-on" reveal).
class _LeftWipe extends CustomClipper<Rect> {
  _LeftWipe(this.factor);
  final double factor;

  @override
  Rect getClip(Size size) {
    // Script glyphs overhang their layout box (slanted swashes), so the clip
    // extends 20% past each side; at factor 1 nothing is cut off.
    final pad = size.width * 0.2;
    return Rect.fromLTWH(
      -pad,
      -size.height,
      (size.width + pad * 2) * factor,
      size.height * 3,
    );
  }

  @override
  bool shouldReclip(_LeftWipe old) => old.factor != factor;
}
