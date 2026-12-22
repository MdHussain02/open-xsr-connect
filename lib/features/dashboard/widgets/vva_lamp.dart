import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// The VVA indicator lamp (lit from 7,000 rpm), shared by both dashboards.
class VvaLamp extends StatelessWidget {
  const VvaLamp({super.key, required this.on, required this.width});
  final bool on;
  final double width;

  static const _asset = 'assets/icons/vva.svg';

  Widget _mark(Color color) => SvgPicture.asset(
    _asset,
    width: width,
    height: width * 23 / 127, // the artwork's shape
    colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
  );

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: on ? 'VVA active' : 'VVA inactive',
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: on ? 1 : 0),
        duration: Duration(milliseconds: on ? 90 : 260),
        curve: Curves.easeOut,
        builder: (context, t, _) => Stack(
          clipBehavior: Clip.none,
          children: [
            // Glow.
            if (t > 0)
              Opacity(
                opacity: t * 0.85,
                child: ImageFiltered(
                  imageFilter: ImageFilter.blur(
                    sigmaX: width * 0.06,
                    sigmaY: width * 0.06,
                  ),
                  child: _mark(Colors.white),
                ),
              ),
            _mark(Color.lerp(const Color(0x26FFFFFF), Colors.white, t)!),
          ],
        ),
      ),
    );
  }
}
