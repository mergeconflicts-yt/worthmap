// X43b / X43c / X43d (SPEC 6.7; SCREENS X43b–X43d): allocation.
//
// The group chips, the ring, the key and the group rows. Whole percents add
// to 100%; a Missing group makes the total and the shares Missing.

import 'package:contour/app/portfolio_gateway.dart';
import 'package:contour/design/design.dart';
import 'package:contour/domain/investments/allocation.dart';
import 'package:contour/features/investments/portfolio_models.dart';
import 'package:contour/features/investments/x43b_allocation.dart';
import 'package:contour/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'portfolio_golden_view.dart';

Widget _app(Widget child) => MaterialApp(
      theme: AppTheme.dark(),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: SectionScope(section: Section.wealth, child: child),
    );

PortfolioView _withMissingValue() {
  final base = portfolioGoldenView();
  return PortfolioView(
    mainCurrency: base.mainCurrency,
    value: null,
    valueMissing: true,
    valueEstimated: false,
    todayChange: null,
    todayPercent: null,
    unrealised: null,
    unrealisedPercent: null,
    realisedThisYear: null,
    year: 2026,
    investedMissing: true,
    holdings: <PortfolioHoldingView>[
      ...base.holdings,
      const PortfolioHoldingView(
        symbol: 'MISS',
        name: 'No price',
        assetClass: 'stocks',
        value: null,
        exchange: 'US',
        sector: 'Technology',
      ),
    ],
    regularInvestments: const <PortfolioRegularView>[],
    heroSeries: const <PortfolioPoint>[],
    currencies: base.currencies,
  );
}

void main() {
  Future<void> pumpScreen(WidgetTester tester, Widget child) async {
    await tester.binding.setSurfaceSize(const Size(420, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(child);
    await tester.pumpAndSettle();
  }

  Future<void> scrollTo(WidgetTester tester, Finder finder) async {
    for (var attempt = 0; attempt < 12; attempt++) {
      if (finder.evaluate().isNotEmpty) {
        return;
      }
      await tester.drag(find.byType(ListView).first, const Offset(0, -400));
      await tester.pumpAndSettle();
    }
  }

  testWidgets('the class grouping shows the ring and the groups',
      (tester) async {
    await pumpScreen(
      tester,
      _app(
        X43bAllocation(
          gateway: const UnavailablePortfolioGateway(),
          onBack: () {},
          view: portfolioGoldenView(),
        ),
      ),
    );

    expect(find.text('Allocation'), findsOneWidget);
    expect(find.text('Group by'), findsOneWidget);
    expect(find.text('Class'), findsWidgets);
    expect(find.text('Market'), findsOneWidget);
    expect(find.text('Sector'), findsOneWidget);
    expect(find.text('Currency'), findsOneWidget);
    expect(find.byType(RingChart), findsOneWidget);

    await scrollTo(tester, find.text('Groups'));
    expect(find.text('Stocks'), findsWidgets);
    expect(find.text('Equity ETFs'), findsWidgets);
  });

  testWidgets('the market grouping puts cash in its own group', (tester) async {
    await pumpScreen(
      tester,
      _app(
        X43bAllocation(
          gateway: const UnavailablePortfolioGateway(),
          onBack: () {},
          view: portfolioGoldenView(),
        ),
      ),
    );

    await tester.tap(find.text('Market'));
    await tester.pumpAndSettle();

    await scrollTo(tester, find.text('Groups'));
    expect(find.text('Cash'), findsWidgets);
  });

  testWidgets('the sector grouping keeps single stocks only', (tester) async {
    await pumpScreen(
      tester,
      _app(
        X43bAllocation(
          gateway: const UnavailablePortfolioGateway(),
          onBack: () {},
          view: portfolioGoldenView(),
          grouping: AllocationGrouping.sector,
        ),
      ),
    );

    expect(find.text('Off: single stocks only'), findsOneWidget);

    await scrollTo(tester, find.text('Groups'));
    expect(find.text('Technology'), findsWidgets);
  });

  testWidgets('the fund look-through says that no fund is split',
      (tester) async {
    await pumpScreen(
      tester,
      _app(
        X43bAllocation(
          gateway: const UnavailablePortfolioGateway(),
          onBack: () {},
          view: portfolioGoldenView(),
          grouping: AllocationGrouping.sector,
        ),
      ),
    );

    final toggle = find.byType(Switch);
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();

    expect(
      find.text('Fund holdings are not recorded, so the groups do not change.'),
      findsOneWidget,
    );
  });

  testWidgets('a Missing value makes the total Missing', (tester) async {
    await pumpScreen(
      tester,
      _app(
        X43bAllocation(
          gateway: const UnavailablePortfolioGateway(),
          onBack: () {},
          view: _withMissingValue(),
        ),
      ),
    );

    expect(find.text('Missing'), findsWidgets);
    expect(
      find.text(
        'A group has no value, so the total and the shares are Missing.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('the totals card lists the target mix as not set',
      (tester) async {
    await pumpScreen(
      tester,
      _app(
        X43bAllocation(
          gateway: const UnavailablePortfolioGateway(),
          onBack: () {},
          view: portfolioGoldenView(),
        ),
      ),
    );

    await scrollTo(tester, find.text('Target mix'));
    expect(find.text('Not set'), findsOneWidget);
  });

  testWidgets('an unavailable read says so', (tester) async {
    await pumpScreen(
      tester,
      _app(
        X43bAllocation(
          gateway: const UnavailablePortfolioGateway(),
          onBack: () {},
        ),
      ),
    );

    expect(find.text('Allocation is not available'), findsOneWidget);
  });
}
