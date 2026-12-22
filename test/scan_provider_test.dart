import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moto_companion/state/providers.dart';

void main() {
  test('leaving the Connect screen ends the search', () async {
    var ended = false;
    final search = StreamController<int>(onCancel: () => ended = true);
    final provider = StreamProvider.autoDispose<int>(
      (ref) => searchUntilLeft(ref, search.stream),
    );
    final box = ProviderContainer();
    addTearDown(box.dispose);

    final watching = box.listen(provider, (_, _) {});
    search.add(7);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(box.read(provider).value, 7);
    expect(ended, isFalse);

    watching.close();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(ended, isTrue);
  });
}
