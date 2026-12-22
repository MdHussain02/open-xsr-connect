import 'package:flutter/material.dart';

import '../../ble/telemetry.dart';
import '../theme/app_colors.dart';

/// Bike connection indicator: a dim broken link when disconnected, pulsing
/// while connecting, and a lit badge with a closed link when connected.
class LinkIcon extends StatefulWidget {
  const LinkIcon({super.key, required this.status, this.size = 26});
  final LinkStatus status;
  final double size;

  @override
  State<LinkIcon> createState() => _LinkIconState();
}

class _LinkIconState extends State<LinkIcon>
    with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );

  @override
  void initState() {
    super.initState();
    _update();
  }

  @override
  void didUpdateWidget(LinkIcon old) {
    super.didUpdateWidget(old);
    _update();
  }

  void _update() {
    if (!widget.status.isBusy) {
      _pulse.stop();
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final on = widget.status.isConnected;
    final busy = widget.status.isBusy;
    final icon = AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      padding: EdgeInsets.all(widget.size * 0.28),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: on ? AppColors.textHigh : const Color(0x00FFFFFF),
        border: Border.all(
          color: on ? AppColors.textHigh : AppColors.surfaceLine,
          width: 1.5,
        ),
        boxShadow: [
          if (on) const BoxShadow(color: Color(0x66FFFFFF), blurRadius: 12),
        ],
      ),
      child: Icon(
        on || busy ? Icons.link_rounded : Icons.link_off_rounded,
        size: widget.size,
        color: on
            ? AppColors.bg
            : (busy ? AppColors.textHigh : AppColors.textLow),
      ),
    );
    return Semantics(
      label: on
          ? 'Bike connected'
          : (busy ? 'Connecting to bike' : 'Bike not connected'),
      child: busy
          ? FadeTransition(
              opacity: Tween(begin: 0.35, end: 1.0).animate(_pulse),
              child: icon,
            )
          : icon,
    );
  }
}
