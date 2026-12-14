import 'package:flutter/material.dart';

import '../../ble/telemetry.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

/// A small status pill showing the current link state.
class ConnectionPill extends StatelessWidget {
  const ConnectionPill({super.key, required this.status, this.name});

  final LinkStatus status;
  final String? name;

  @override
  Widget build(BuildContext context) {
    final (color, label) = switch (status) {
      LinkStatus.connected => (AppColors.success, name ?? 'Connected'),
      LinkStatus.scanning => (AppColors.info, 'Scanning…'),
      LinkStatus.connecting => (AppColors.info, 'Connecting…'),
      LinkStatus.negotiating => (AppColors.info, 'Pairing…'),
      LinkStatus.error => (AppColors.danger, 'Error'),
      LinkStatus.disconnected => (AppColors.textLow, 'Disconnected'),
    };
    return Container(
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md, vertical: AppSpacing.sm),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: AppSpacing.brXl,
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _Dot(color: color, pulsing: status.isBusy),
          const SizedBox(width: 8),
          Text(label,
              style: Theme.of(context)
                  .textTheme
                  .labelMedium
                  ?.copyWith(color: color)),
        ],
      ),
    );
  }
}

class _Dot extends StatefulWidget {
  const _Dot({required this.color, required this.pulsing});
  final Color color;
  final bool pulsing;

  @override
  State<_Dot> createState() => _DotState();
}

class _DotState extends State<_Dot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final o = widget.pulsing ? (0.4 + _c.value * 0.6) : 1.0;
        return Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(
            color: widget.color.withValues(alpha: o),
            shape: BoxShape.circle,
          ),
        );
      },
    );
  }
}
