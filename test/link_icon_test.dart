import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moto_companion/ble/telemetry.dart';
import 'package:moto_companion/core/widgets/link_icon.dart';

void main() {
  testWidgets('lights up only when the bike is connected', (t) async {
    Future<void> show(LinkStatus s) async {
      await t.pumpWidget(MaterialApp(home: Center(child: LinkIcon(status: s))));
      await t.pump(const Duration(milliseconds: 300));
    }

    await show(LinkStatus.disconnected);
    expect(find.byIcon(Icons.link_off_rounded), findsOneWidget);
    await show(LinkStatus.connecting);
    expect(find.bySemanticsLabel('Connecting to bike'), findsOneWidget);
    await show(LinkStatus.connected);
    expect(find.byIcon(Icons.link_rounded), findsOneWidget);
    expect(find.bySemanticsLabel('Bike connected'), findsOneWidget);
    await show(LinkStatus.disconnected);
    expect(find.bySemanticsLabel('Bike not connected'), findsOneWidget);
  });
}
