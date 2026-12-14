import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:liquid_glass_renderer/liquid_glass_renderer.dart';

import '../theme/app_colors.dart';

/// Bottom-navigation shell: a floating, icon-only capsule that hovers over
/// the content (Instagram-style).
///
/// * iOS: real Liquid Glass (refraction + frost) via liquid_glass_renderer,
///   iOS 27 dark preset.
/// * Android: frosted dark glass (backdrop blur + hairline edge).
///
/// The body extends underneath the bar ([Scaffold.extendBody]), so Scaffold
/// adds the bar's height to `MediaQuery.padding.bottom` for the tab screens;
/// they add that to their scroll padding so the last item clears the bar.
class NavScaffold extends StatelessWidget {
  const NavScaffold({super.key, required this.shell});

  final StatefulNavigationShell shell;

  static const double barHeight = 64;
  static const double _sideInset = 24;
  static const double _radius = barHeight / 2;

  static const _items = [
    (Icons.home_outlined, Icons.home_rounded, 'Dashboard'),
    (
      Icons.insert_chart_outlined_rounded,
      Icons.insert_chart_rounded,
      'Ride Info',
    ),
    (Icons.map_outlined, Icons.map_rounded, 'Map'),
    (Icons.settings_outlined, Icons.settings_rounded, 'Settings'),
  ];

  void _select(int i) {
    if (i != shell.currentIndex) HapticFeedback.selectionClick();
    shell.goBranch(i, initialLocation: i == shell.currentIndex);
  }

  @override
  Widget build(BuildContext context) {
    final isIOS = Theme.of(context).platform == TargetPlatform.iOS;
    final safeBottom = MediaQuery.paddingOf(context).bottom;

    final content = _BarContent(
      items: _items,
      index: shell.currentIndex,
      onSelect: _select,
    );

    return Scaffold(
      extendBody: true,
      body: shell,
      bottomNavigationBar: Padding(
        padding: EdgeInsets.fromLTRB(
          _sideInset,
          0,
          _sideInset,
          math.max(safeBottom, 12) + 6,
        ),
        child: SizedBox(
          height: barHeight,
          child: isIOS
              ? _LiquidGlassBar(child: content)
              : _FrostedBar(child: content),
        ),
      ),
    );
  }
}

/// iOS: Liquid Glass capsule. Icons are painted on top of the glass.
class _LiquidGlassBar extends StatelessWidget {
  const _LiquidGlassBar({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LiquidGlassLayer(
      settings: LiquidGlassSettings.ios27Regular(brightness: Brightness.dark),
      child: LiquidGlass(
        shape: const LiquidRoundedSuperellipse(
          borderRadius: NavScaffold._radius,
        ),
        shadows: const [
          BoxShadow(
            color: Color(0x66000000),
            offset: Offset(0, 10),
            blurRadius: 30,
          ),
        ],
        child: child,
      ),
    );
  }
}

/// Android: frosted dark glass capsule.
class _FrostedBar extends StatelessWidget {
  const _FrostedBar({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(NavScaffold._radius));
    return DecoratedBox(
      decoration: const BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: Color(0x99000000),
            offset: Offset(0, 10),
            blurRadius: 30,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: radius,
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xB32A2A2A), Color(0xB3141414)],
              ),
              border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Icons plus the sliding selection pill (shared by both bar styles).
class _BarContent extends StatelessWidget {
  const _BarContent({
    required this.items,
    required this.index,
    required this.onSelect,
  });

  final List<(IconData, IconData, String)> items;
  final int index;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final slot = c.maxWidth / items.length;
        const pillH = 48.0;
        final pillW = math.min(slot - 10, 76.0);
        return Stack(
          children: [
            AnimatedPositioned(
              duration: const Duration(milliseconds: 320),
              curve: Curves.easeOutBack,
              left: slot * index + (slot - pillW) / 2,
              top: (c.maxHeight - pillH) / 2,
              width: pillW,
              height: pillH,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(pillH / 2),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.10),
                  ),
                ),
              ),
            ),
            Row(
              children: [
                for (var i = 0; i < items.length; i++)
                  Expanded(
                    child: _NavIcon(
                      outlined: items[i].$1,
                      filled: items[i].$2,
                      label: items[i].$3,
                      selected: i == index,
                      onTap: () => onSelect(i),
                    ),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _NavIcon extends StatelessWidget {
  const _NavIcon({
    required this.outlined,
    required this.filled,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData outlined, filled;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      button: true,
      selected: selected,
      child: Tooltip(
        message: label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Center(
            child: AnimatedScale(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutBack,
              scale: selected ? 1.08 : 1.0,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: Icon(
                  selected ? filled : outlined,
                  key: ValueKey(selected),
                  size: 27,
                  color: selected
                      ? AppColors.textHigh
                      : const Color(0xFF8A8A8A),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
