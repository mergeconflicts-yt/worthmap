// P4-09 (SPEC 6.6, 9.5; SCREENS X49): the demo shares-from-work grant.
//
// The demo composition seeds one RSU grant on the brokerage account. X40 opens
// X49 from the "Unvested shares" row, and the screen shows the Expected vests
// at today's price, never as owned shares.

import 'package:contour/app/app.dart';
import 'package:contour/app/composition/app_composition.dart';
import 'package:contour/design/design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the demo shares from work open from the Wealth row',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 5000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final router = await AppComposition.build();
    await tester.pumpWidget(ContourApp(router: router));
    await tester.pumpAndSettle();

    await tester.tap(
      find.descendant(
        of: find.byType(AppTabBar),
        matching: find.text('Wealth'),
      ),
    );
    await tester.pumpAndSettle();

    final row = find.text('Unvested shares');
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();

    expect(find.text('Shares from work'), findsOneWidget);
    // Four quarterly vests of 20 shares in the next 12 months.
    expect(
      find.text("80 shares at today's price of \$250.00."),
      findsOneWidget,
    );
    expect(find.textContaining('20,000'), findsWidgets);
    expect(find.text('Coming'), findsOneWidget);
    expect(find.text('Vest · 20 shares'), findsNWidgets(4));
    expect(find.text('ACME'), findsOneWidget);
  });
}
