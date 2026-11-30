// X43 with the demo composition: the real Appendix A portfolio.
//
// The demo seeds the 12 positions, the trades, the quotes and the two FX
// pairs. The hub shows $129,800, today's change and 12 holdings with the cash
// row.

import 'package:contour/app/app.dart';
import 'package:contour/app/composition/app_composition.dart';
import 'package:contour/core/money.dart';
import 'package:contour/design/design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the demo portfolio opens from the Wealth tile', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 4600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final router = await AppComposition.build();
    await tester.pumpWidget(ContourApp(router: router));
    await tester.pumpAndSettle();

    // Home's Quick look Investments tile reads the same portfolio as X43.
    expect(find.textContaining('129,800'), findsOneWidget);
    expect(find.text(r'+$550 today'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(AppTabBar),
        matching: find.text('Wealth'),
      ),
    );
    await tester.pumpAndSettle();

    final tile = find.descendant(
      of: find.byType(TypeTile),
      matching: find.text('Investments'),
    );
    expect(tile, findsWidgets);
    await tester.tap(tile.first);
    await tester.pumpAndSettle();

    expect(find.textContaining('129,800'), findsWidgets);
    expect(find.textContaining(r'+$550'), findsWidgets);
    expect(find.text('12 holdings'), findsOneWidget);
    expect(find.textContaining(r'+$31,600'), findsOneWidget);
    expect(find.textContaining('32.2% on cost'), findsOneWidget);
    expect(find.textContaining(r'+$2,140'), findsOneWidget);
    // The hero line is the synthetic demo session and ends on the total.
    final chart = tester.widget<AreaLineChart>(find.byType(AreaLineChart));
    expect(chart.points.first.label, '9:30 AM');
    expect(chart.points.last.label, '4:00 PM');
    expect(chart.points.last.amount, Money.fromMinor(12980000, Currency.usd));
    // Bubbles is the default view; the list names each holding.
    expect(find.byType(BubblePack), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('List')));
    await tester.pumpAndSettle();
    expect(find.text('VTI'), findsWidgets);
    expect(find.text('NVDA'), findsOneWidget);
    expect(find.text('Cash'), findsOneWidget);
    expect(find.text('no return'), findsOneWidget);
    // The currency split from the demo holdings.
    expect(find.text('By currency'), findsOneWidget);
    expect(find.textContaining('82.9%'), findsOneWidget);
    expect(find.text('Regular investments'), findsOneWidget);
    expect(find.textContaining(r'$500'), findsOneWidget);
  });
}
