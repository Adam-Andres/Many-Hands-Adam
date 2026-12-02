import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Same layout as the Home summary boxes: on a narrow phone "Need someone" wraps,
// and all three boxes must still be the same height.
void main() {
  testWidgets('summary boxes stay the same height when a label wraps', (tester) async {
    Widget box(String label) => Expanded(
          child: Card(
            key: ValueKey(label),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(children: [
                const Text('12', style: TextStyle(fontSize: 24)),
                Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, height: 1.2)),
              ]),
            ),
          ),
        );
    tester.view.physicalSize = const Size(320, 640); // a small phone
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [box('Your tasks'), box('Need someone'), box('Overdue')]),
          ),
        ),
      ),
    ));
    final h = [for (final l in ['Your tasks', 'Need someone', 'Overdue']) tester.getSize(find.byKey(ValueKey(l))).height];
    final need = tester.getSize(find.text('Need someone')).height;
    final your = tester.getSize(find.text('Overdue')).height;
    expect(need, greaterThan(your), reason: 'label should wrap on a 320px phone for this test to mean anything');
    expect(h.toSet().length, 1, reason: 'heights were $h');
  });
}
