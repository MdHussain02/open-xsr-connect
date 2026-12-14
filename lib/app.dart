import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'phone/phone_forwarder.dart';
import 'state/providers.dart';

class MotoCompanionApp extends ConsumerWidget {
  const MotoCompanionApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Keep the phone → meter forwarder alive for the whole app session.
    ref.listen(phoneForwarderProvider, (_, __) {});
    // Reconnect to the saved bike, if any.
    ref.listen(autoReconnectProvider, (_, __) {});
    return MaterialApp.router(
      title: 'XSR Connect',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.dark,
      routerConfig: appRouter,
    );
  }
}
