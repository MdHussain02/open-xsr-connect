import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../splash/brand_mark.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('About')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          const SizedBox(height: AppSpacing.lg),
          const Center(child: BrandMark(size: 96)),
          const SizedBox(height: AppSpacing.lg),
          Center(child: Text('XSR Connect', style: t.headlineMedium)),
          Center(
            child: Text('Version 0.3.0 · personal build', style: t.bodyMedium),
          ),
          const SizedBox(height: AppSpacing.xl),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Compatibility', style: t.titleMedium),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'Works with Yamaha motorcycles over Bluetooth LE. '
                    'This is an independent, local-first companion app built '
                    'for personal use.',
                    style: t.bodyMedium,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    'Not affiliated with, endorsed by, or connected to Yamaha '
                    'Motor Co. All product and company names are trademarks of '
                    'their respective owners.',
                    style: t.bodyMedium?.copyWith(color: AppColors.textLow),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Privacy', style: t.titleMedium),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'Your rides and vehicle data stay on this device. '
                    'No account, no tracking. The map needs the internet: '
                    'the area you view, what you search for, and the start '
                    'and end of a route go to OpenStreetMap\'s services. '
                    'Petrol prices come from a public service, which only '
                    'gets the name of the nearest big city.',
                    style: t.bodyMedium,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
