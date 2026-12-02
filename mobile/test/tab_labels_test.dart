import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:many_hands/main.dart';
import 'package:many_hands/screens/shell.dart';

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

  const tabs = [
    (Icons.home_outlined, Icons.home, 'Home'),
    (Icons.assignment_outlined, Icons.assignment, 'Issues'),
    (Icons.calendar_today_outlined, Icons.calendar_today, 'Calendar'),
    (Icons.chat_bubble_outline, Icons.chat_bubble, 'Chat'),
    (Icons.auto_awesome_outlined, Icons.auto_awesome, 'Search'),
    (Icons.people_outline, Icons.people, 'Members'),
  ];

  // Phone widths: small Android, iPhone SE/mini, standard iPhone; text sizes: normal and
  // the larger iPhone/Android text settings.
  for (final width in [320.0, 375.0, 393.0]) {
    for (final scale in [1.0, 1.35, 2.0]) {
      testWidgets('tab labels stay on one line at ${width.toInt()}px, text size x$scale', (tester) async {
        tester.view.physicalSize = Size(width, 700);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final base = appTheme(Brightness.light);
        await tester.pumpWidget(MaterialApp(
          theme: base.copyWith(textTheme: base.textTheme.apply(fontFamily: 'Roboto')),
          builder: (context, child) =>
              MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
          home: Scaffold(bottomNavigationBar: AppBottomBar(tabs: tabs, selected: 5, onSelect: (_) {})),
        ));
        final heights = <double>{};
        for (final t in tabs) {
          final l = t.$3;
          final text = tester.renderObject<RenderParagraph>(find.text(l));
          expect(text.didExceedMaxLines, isFalse, reason: '$l was cut off');
          expect(tester.getSize(find.text(l)).width, lessThanOrEqualTo(width / tabs.length), reason: '$l is wider than its tab');
          heights.add(tester.getSize(find.text(l)).height);
        }
        expect(heights.length, 1, reason: 'labels have different heights (one wrapped): $heights');
      });
    }
  }
}
