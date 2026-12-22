import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:moto_companion/features/tour/tour_screen.dart';
import 'package:moto_companion/features/tour/tour_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<void> open(WidgetTester t) async {
    SharedPreferences.setMockInitialValues({});
    await t.pumpWidget(
      MaterialApp.router(
        routerConfig: GoRouter(
          initialLocation: '/tour',
          routes: [
            GoRoute(
              path: '/tour',
              builder: (_, _) => const TourScreen(hero: SizedBox()),
            ),
            GoRoute(
              path: '/dashboard',
              builder: (_, _) => const Text('DASHBOARD'),
            ),
            GoRoute(
              path: '/scan-bike',
              builder: (_, _) => Scaffold(appBar: AppBar()),
            ),
          ],
        ),
      ),
    );
    await t.pump();
  }

  // The "connecting" icon never stops pulsing, so no pumpAndSettle.
  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('walks through connecting and ends at the scanner', (t) async {
    await open(t);
    expect(await TourStore.seen(), isFalse);
    for (final title in [
      'Find the code under the seat',
      'Connect in three steps',
      'Ready to ride',
    ]) {
      await t.tap(find.text('Next'));
      await settle(t);
      expect(find.text(title), findsOneWidget);
    }
    await t.tap(find.text('Scan the code on my bike'));
    await settle(t);
    expect(find.byType(BackButton), findsOneWidget);
    await t.tap(find.byType(BackButton));
    await settle(t);
    expect(find.text('DASHBOARD'), findsOneWidget);
    expect(await TourStore.seen(), isTrue);
  });

  testWidgets('skipping goes to the dashboard and is remembered', (t) async {
    await open(t);
    await t.tap(find.text('Skip tour'));
    await settle(t);
    expect(find.text('DASHBOARD'), findsOneWidget);
    expect(await TourStore.seen(), isTrue);
  });
}
