import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moto_companion/features/dashboard/widgets/ignition.dart';

void main() {
  testWidgets('parts arrive in turn, and only on the first visit', (t) async {
    Widget screen() => MaterialApp(
      home: Ignition(
        builder: (_, intro) => Column(
          children: [
            Arrive(intro: intro, atMs: 0, child: const Text('first')),
            Arrive(intro: intro, atMs: 1500, child: const Text('second')),
          ],
        ),
      ),
    );
    double shown(String s) => t
        .widget<Opacity>(
          find.ancestor(of: find.text(s), matching: find.byType(Opacity)).first,
        )
        .opacity;

    await t.pumpWidget(screen());
    await t.pump();
    await t.pump(const Duration(milliseconds: 1000));
    expect(shown('first'), 1);
    expect(shown('second'), 0);
    await t.pumpAndSettle();
    expect(shown('second'), 1);

    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(screen());
    expect(shown('second'), 1);
  });
}
