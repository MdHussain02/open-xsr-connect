import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:liquid_glass_renderer/liquid_glass_renderer.dart';

import 'app.dart';
import 'ble/telemetry_map.dart';
import 'data/app_database.dart';
import 'phone/phone_forwarder.dart';
import 'state/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final db = await openAppDatabase();
  // Decoding map for the bike's live data (built from a capture).
  await TelemetryMapStore.instance.load();
  // The floating nav bar is Liquid Glass on iOS: compile its shaders now so
  // the first frame doesn't hitch.
  if (defaultTargetPlatform == TargetPlatform.iOS) {
    await LiquidGlass.precache();
  }

  final container = ProviderContainer(
    overrides: [databaseProvider.overrideWithValue(db)],
  );
  // These run even when the bike woke the app and there is no screen:
  // calls and messages for the meter, and connecting to the saved bike.
  container.listen(phoneForwarderProvider, (_, __) {});
  container.listen(autoReconnectProvider, (_, __) {});

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const MotoCompanionApp(),
    ),
  );
}
