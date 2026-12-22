import 'package:flutter/material.dart';

/// Runs the dashboard's opening once per app launch, like switching the
/// ignition on. Later visits (or turning the phone) show everything at once,
/// so live readings are never hidden on a ride.
class Ignition extends StatefulWidget {
  const Ignition({super.key, required this.builder, this.once = true});
  final Widget Function(BuildContext context, Animation<double> intro) builder;

  /// False replays it every time this widget appears (the app tour).
  final bool once;

  static const totalMs = 2600;

  @override
  State<Ignition> createState() => _IgnitionState();
}

class _IgnitionState extends State<Ignition>
    with SingleTickerProviderStateMixin {
  static bool _played = false;

  late final _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: Ignition.totalMs),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context) || (widget.once && _played)) {
      _intro.value = 1;
    } else {
      _intro.forward();
    }
    if (widget.once) _played = true;
  }

  @override
  void dispose() {
    _intro.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _intro);
}

/// Progress of the part of [intro] between two times, 0..1.
double introPart(
  Animation<double> intro,
  int fromMs,
  int toMs, [
  Curve curve = Curves.linear,
]) => Interval(
  fromMs / Ignition.totalMs,
  toMs / Ignition.totalMs,
  curve: curve,
).transform(intro.value);

/// Brings [child] in at [atMs] of the opening: it fades in while moving from
/// [from] (in logical pixels) and growing from [scale].
class Arrive extends StatelessWidget {
  const Arrive({
    super.key,
    required this.intro,
    required this.atMs,
    this.forMs = 450,
    this.from = Offset.zero,
    this.scale = 1,
    required this.child,
  });
  final Animation<double> intro;
  final int atMs;
  final int forMs;
  final Offset from;
  final double scale;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: intro,
    child: child,
    builder: (context, child) {
      final end = atMs + forMs;
      final move = introPart(intro, atMs, end, Curves.easeOutBack);
      return Opacity(
        opacity: introPart(intro, atMs, end, Curves.easeOut),
        child: Transform.translate(
          offset: from * (1 - move),
          child: Transform.scale(
            scale: scale + (1 - scale) * move,
            child: child,
          ),
        ),
      );
    },
  );
}
