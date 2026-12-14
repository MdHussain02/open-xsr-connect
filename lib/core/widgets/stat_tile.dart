import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';

/// A compact labelled value tile used across dashboards and ride summaries.
/// Label at the top, value pinned to the bottom, optional fill bar beneath.
class StatTile extends StatelessWidget {
  const StatTile({
    super.key,
    required this.label,
    required this.value,
    this.unit,
    this.icon,
    this.accent,
    this.fill,
    this.valueSize = 30,
  });

  final String label;
  final String value;
  final String? unit;
  final IconData? icon;
  final Color? accent;

  /// 0..1 fill shown as a bar under the value, or null for no bar.
  final double? fill;
  final double valueSize;

  @override
  Widget build(BuildContext context) {
    final c = accent ?? AppColors.accent;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 14, 10, 14),
      decoration: BoxDecoration(
        color: const Color(0xFF0E0E0E),
        borderRadius: AppSpacing.brLg,
        border: Border.all(color: AppColors.surfaceLine),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 16, color: AppColors.textHigh),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    label.toUpperCase(),
                    maxLines: 1,
                    style: AppTypography.readout(AppColors.textMid, size: 12)
                        .copyWith(
                            fontWeight: FontWeight.w600, letterSpacing: 0.3),
                  ),
                ),
              ),
            ],
          ),
          const Spacer(),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: Text(
                  value,
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                  style: AppTypography.readout(AppColors.textHigh,
                          size: valueSize)
                      .copyWith(
                          fontStyle: FontStyle.italic,
                          fontWeight: FontWeight.w800),
                ),
              ),
              if (unit != null) ...[
                const SizedBox(width: 4),
                Text(
                  unit!,
                  style: AppTypography.readout(AppColors.textHigh, size: 15)
                      .copyWith(
                          fontStyle: FontStyle.italic,
                          fontWeight: FontWeight.w600),
                ),
              ],
            ],
          ),
          if (fill != null) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: SizedBox(
                height: 6,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Container(color: AppColors.surfaceLine),
                    FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: fill!.clamp(0.0, 1.0),
                      child: Container(
                        decoration: BoxDecoration(
                          color: c,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
