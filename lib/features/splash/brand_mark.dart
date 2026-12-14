import 'package:flutter/material.dart';

/// The app logo (assets/brand/logo_mark.png — white on transparent).
///
/// [size] is the logo height; width follows the image's aspect ratio.
/// [arc] and [mono] (0..1) drive the launch animation: [arc] fades the logo
/// in, [mono] scales it up to full size. Both default to 1 (static logo).
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 140, this.arc = 1, this.mono = 1});

  final double size;
  final double arc;
  final double mono;

  static const String asset = 'assets/brand/logo_mark.png';
  static const double _aspect = 815 / 619;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: arc.clamp(0.0, 1.0),
      child: Transform.scale(
        scale: 0.85 + 0.15 * mono.clamp(0.0, 1.0),
        child: Image.asset(
          asset,
          height: size,
          width: size * _aspect,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
        ),
      ),
    );
  }
}
