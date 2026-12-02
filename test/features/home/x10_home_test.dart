// X10 (SCREENS X10): Home with a summary.
import 'package:contour/core/dates.dart';
import 'package:contour/design/design.dart';
import 'package:contour/features/home/home_main_number.dart';
import 'package:contour/features/home/home_models.dart';
import 'package:contour/features/home/x10_home.dart';
import 'package:contour/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_home_gateway.dart';

Widget _app(Widget child) => MaterialApp(
      theme: AppTheme.light(),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: SectionScope(
        section: Section.home,
        child: child,
      ),
    );

void main() {
  testWidgets('Home shows the summary values', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 2200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _app(
        X10Home(
          gateway: const FakeHomeGateway(),
          onInbox: () {},
          onSettings: () {},
          onSpending: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('NET WORTH'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (Widget widget) =>
            widget is Text &&
            (widget.data ?? '').replaceAll('\u200B', '').contains('187,822'),
      ),
      findsOneWidget,
    );
    expect(
      find.text('18.8% of \$1,000,000 target · Dec 2040'),
      findsOneWidget,
    );
    expect(find.text(r'+$16,900'), findsOneWidget);
    expect(find.text('Quick look'), findsOneWidget);
    expect(find.text('Cash'), findsOneWidget);
    expect(find.text('Card bill'), findsOneWidget);
    // The card tile's line is the card name, not an "Owes" prefix.
    expect(find.text('Visa card'), findsWidgets);
    expect(find.textContaining('Owes'), findsNothing);
    expect(find.text('+\$550 today'), findsOneWidget);
    expect(find.text('This month'), findsOneWidget);
    expect(find.text('\$8,200'), findsOneWidget);
    expect(find.text('\$3,940'), findsOneWidget);
    expect(find.text('of \$5,200 limit · 76%'), findsOneWidget);
    // No number on X10 shows a decimal place.
    expect(find.text('35%'), findsOneWidget);
    expect(find.text('13%'), findsOneWidget);
    expect(find.text('52%'), findsOneWidget);
    expect(find.text('SHOW AS TABLE'), findsNothing);
    expect(find.text('Investments'), findsOneWidget);
    expect(find.text('Next 30 days'), findsOneWidget);
    expect(find.textContaining('Netflix'), findsWidgets);
  });

  testWidgets('This month tiles carry no icon and the meter stays inside', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 2200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _app(
        X10Home(
          gateway: const FakeHomeGateway(),
          onInbox: () {},
          onSettings: () {},
          onSpending: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    final card = find.ancestor(
      of: find.text('This month'),
      matching: find.byType(GlassCard),
    );
    expect(
      find.descendant(of: card, matching: find.byType(IconTile)),
      findsNothing,
    );
    final spentTile = find.byWidgetPredicate(
      (Widget widget) =>
          widget is Semantics &&
          (widget.properties.label ?? '').startsWith('Spent'),
    );
    expect(
      find.descendant(of: spentTile, matching: find.byType(CapsuleMeter)),
      findsOneWidget,
    );
    // The value keeps no cents and the share keeps no decimal place.
    expect(find.textContaining('.00'), findsNothing);
    expect(find.textContaining('76.0%'), findsNothing);
  });

  testWidgets('a missing balance is not zero', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final summary = demoSummary;
    await tester.pumpWidget(
      _app(
        X10Home(
          gateway: FakeHomeGateway(
            summary: HomeSummary(
              currencyCode: summary.currencyCode,
              month: summary.month,
              monthDay: summary.monthDay,
              monthDays: summary.monthDays,
              inboxCount: 0,
              repeatingCount: 0,
              accountCount: 0,
              netWorthSeries: const <HomeSeriesPoint>[],
              upcoming: const <HomeUpcomingItem>[],
            ),
          ),
          onInbox: () {},
          onSettings: () {},
          onSpending: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('-'),
      findsWidgets,
    );
    expect(
      find.text('No payments are due in the next 30 days.'),
      findsOneWidget,
    );
    expect(find.textContaining('target'), findsNothing);
    expect(find.text(r'$0.00'), findsNothing);
  });

  testWidgets('the spent main number replaces the hero and its lines',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 2200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _app(
        X10Home(
          gateway: const FakeHomeGateway(),
          onInbox: () {},
          onSettings: () {},
          onSpending: () {},
          mainNumber: HomeMainNumber.spentThisMonth,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('SPENT THIS MONTH'), findsOneWidget);
    expect(find.text(r'$3,940'), findsWidgets);
    expect(find.text('of \$5,200 limit · 76%'), findsOneWidget);
    expect(find.text('NET WORTH'), findsNothing);
    expect(find.textContaining('target'), findsNothing);
    expect(find.byType(AreaLineChart), findsNothing);
  });

  testWidgets('the cash main number shows cash and its line', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 2200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _app(
        X10Home(
          gateway: const FakeHomeGateway(),
          onInbox: () {},
          onSettings: () {},
          onSpending: () {},
          mainNumber: HomeMainNumber.cash,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('CASH YOU CAN USE'), findsOneWidget);
    expect(find.text(r'$21,450'), findsWidgets);
    expect(find.text('available now'), findsWidgets);
    expect(find.text('NET WORTH'), findsNothing);
  });

  testWidgets('the available hero opens X14', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 2200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var opened = 0;
    await tester.pumpWidget(
      _app(
        X10Home(
          gateway: const FakeHomeGateway(),
          onInbox: () {},
          onSettings: () {},
          onSpending: () {},
          mainNumber: HomeMainNumber.availableUntil,
          onAvailable: () => opened += 1,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('AVAILABLE UNTIL'), findsOneWidget);
    await tester.tap(find.textContaining('19,017'));
    await tester.pumpAndSettle();

    expect(opened, 1);
  });

  testWidgets('needs action shows the Inbox and the next payment',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _app(
        X10Home(
          gateway: const FakeHomeGateway(),
          onInbox: () {},
          onSettings: () {},
          onSpending: () {},
          today: LocalDate(2026, 10, 13),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Needs action'), findsOneWidget);
    expect(find.text('12 items to check'), findsOneWidget);
    expect(find.text('Netflix'), findsWidgets);
    expect(find.text('18 Oct'), findsWidgets);
    expect(find.text('−\$17.99'), findsWidgets);
  });

  testWidgets('needs action is absent when no fact exists', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 2200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final summary = demoSummary;
    await tester.pumpWidget(
      _app(
        X10Home(
          gateway: FakeHomeGateway(
            summary: HomeSummary(
              currencyCode: summary.currencyCode,
              month: summary.month,
              monthDay: summary.monthDay,
              monthDays: summary.monthDays,
              inboxCount: 0,
              repeatingCount: 0,
              accountCount: 1,
              netWorthSeries: const <HomeSeriesPoint>[],
              upcoming: const <HomeUpcomingItem>[],
            ),
          ),
          onInbox: () {},
          onSettings: () {},
          onSpending: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Needs action'), findsNothing);
  });

  testWidgets('the net worth hero opens X40b', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 2200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var opened = 0;
    await tester.pumpWidget(
      _app(
        X10Home(
          gateway: const FakeHomeGateway(),
          onInbox: () {},
          onSettings: () {},
          onSpending: () {},
          onAbout: () => opened += 1,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.textContaining('187,822').first);
    await tester.pumpAndSettle();

    expect(opened, 1);
  });

  testWidgets('the search row opens X15', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 2200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var opened = 0;
    await tester.pumpWidget(
      _app(
        X10Home(
          gateway: const FakeHomeGateway(),
          onInbox: () {},
          onSettings: () {},
          onSpending: () {},
          onSearch: () => opened += 1,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Search'), findsOneWidget);
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();

    expect(opened, 1);
  });

  testWidgets('the target line masks its amount when amounts are hidden', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _app(
        HiddenAmountsScope(
          hidden: true,
          child: X10Home(
            gateway: const FakeHomeGateway(),
            onInbox: () {},
            onSettings: () {},
            onSpending: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('18.8% of \$······ target · Dec 2040'),
      findsOneWidget,
    );
    expect(find.textContaining(r'$1,000,000'), findsNothing);
  });

  testWidgets('quick look tiles open their pages', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var cash = 0;
    String? card;
    var investments = 0;
    var subscriptions = 0;
    await tester.pumpWidget(
      _app(
        X10Home(
          gateway: const FakeHomeGateway(),
          onInbox: () {},
          onSettings: () {},
          onSpending: () {},
          onCash: () => cash += 1,
          onCard: (String? id) => card = id,
          onInvestments: () => investments += 1,
          onSubscriptions: () => subscriptions += 1,
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (final label in <String>[
      'Cash',
      'Card bill',
      'Investments',
      'Subscriptions',
    ]) {
      await tester.ensureVisible(find.text(label));
      await tester.pump();
      await tester.tap(find.text(label));
      await tester.pump();
    }

    expect(cash, 1);
    expect(card, 'card-1');
    expect(investments, 1);
    expect(subscriptions, 1);
  });

  testWidgets('the first days keep the net worth hero and open the close month',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 3200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _app(
        X10Home(
          gateway: FakeHomeGateway(summary: demoFirstDaysSummary),
          onInbox: () {},
          onSettings: () {},
          onSpending: () {},
          onClose: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    // The net worth hero stays, and the close month is one row.
    expect(find.text('NET WORTH'), findsWidgets);
    expect(find.textContaining('Kept · September 2026'), findsOneWidget);

    // The row opens the close month as a sheet, with the close action.
    await tester.tap(find.textContaining('Kept · September 2026'));
    await tester.pumpAndSettle();

    expect(find.text('Kept · September 2026'), findsWidgets);
    expect(find.text('Open the month close'), findsOneWidget);
    expect(find.textContaining('Kept 47.3% of money in'), findsWidgets);
  });

  testWidgets('a closed month leaves no close row on Home', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 3200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _app(
        X10Home(
          gateway: FakeHomeGateway(summary: demoClosedMonthSummary),
          onInbox: () {},
          onSettings: () {},
          onSpending: () {},
          onClose: () {},
          onSearch: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Kept · September 2026'), findsNothing);
    expect(find.textContaining('Close September 2026'), findsNothing);
  });
}
