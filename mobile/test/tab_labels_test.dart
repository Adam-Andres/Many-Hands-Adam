import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:many_hands/main.dart';

// The six bottom tabs, with the app's real theme, on a small 320px-wide phone.
void main() {
  // Tests normally draw text in a placeholder font where every letter is a wide square.
  // Load real Roboto (what Android uses), shipped with the Flutter SDK, so widths are realistic.
  setUpAll(() async {
    final dir = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
    final loader = FontLoader('Roboto');
    for (final f in ['Roboto-Medium.ttf', 'Roboto-Bold.ttf', 'Roboto-Regular.ttf']) {
      final bytes = File('$dir/$f').readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  });

  testWidgets('every tab label fits on one line on a small phone', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const labels = ['Home', 'Issues', 'Calendar', 'Chat', 'Search', 'Members'];
    await tester.pumpWidget(MaterialApp(
      theme: appTheme(Brightness.light).copyWith(
        textTheme: appTheme(Brightness.light).textTheme.apply(fontFamily: 'Roboto'),
        navigationBarTheme: appTheme(Brightness.light).navigationBarTheme,
      ),
      home: Scaffold(
        bottomNavigationBar: NavigationBar(
          selectedIndex: 5, // selected labels are bold, so test the widest case
          destinations: [for (final l in labels) NavigationDestination(icon: const Icon(Icons.circle), label: l)],
        ),
      ),
    ));
    final slot = 320 / labels.length;
    for (final l in labels) {
      final text = tester.renderObject<RenderParagraph>(find.text(l));
      expect(text.didExceedMaxLines, isFalse, reason: '$l was cut off');
      expect(tester.getSize(find.text(l)).width, lessThanOrEqualTo(slot), reason: '$l is wider than its tab');
      expect(tester.getSize(find.text(l)).height, lessThan(20), reason: '$l wrapped onto two lines');
    }
  });
}
