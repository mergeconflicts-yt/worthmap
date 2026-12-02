// X44 (SPEC 4.5, 6.7; SCREENS X44; flow F11): the holding detail screen.
//
// The hero, the period chips, the price line with the average-cost reference,
// the position facts, the origins and the recorded lots. A missing value shows
// Missing, never 0 (SPEC 4.3).

import 'package:contour/app/portfolio_gateway.dart';
import 'package:contour/design/design.dart';
import 'package:contour/domain/investments/holding_detail.dart';
import 'package:contour/features/investments/holding_detail_models.dart';
import 'package:contour/features/investments/x44_holding.dart';
import 'package:contour/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'holding_golden_view.dart';

Widget _app(Widget child) => MaterialApp(
      theme: AppTheme.dark(),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: SectionScope(section: Section.wealth, child: child),
    );

HoldingDetailView _missingPriceView() {
  final base = holdingGoldenView();
  return HoldingDetailView(
    accountId: base.accountId,
    securityId: base.securityId,
    symbol: base.symbol,
    name: base.name,
    exchange: base.exchange,
    currency: base.currency,
    mainCurrency: base.mainCurrency,
    quantity: base.quantity,
    price: null,
    value: null,
    todayChange: null,
    todayPercent: null,
    yearChange: null,
    yearPercent: null,
    invested: base.invested,
    unrealised: null,
    unrealisedPercent: null,
    realisedAllTime: base.realisedAllTime,
    dividends: null,
    ofInvestments: null,
    ofNetWorth: null,
    averageCost: base.averageCost,
    priceDate: null,
    isEstimated: false,
    sector: null,
    accountName: base.accountName,
    lots: base.lots,
    origins: base.origins,
    series: const <HoldingPeriod, HoldingChartSeries>{},
  );
}

void main() {
  Future<void> scrollTo(WidgetTester tester, Finder finder) async {
    for (var attempt = 0; attempt < 12; attempt++) {
      if (finder.evaluate().isNotEmpty) {
        return;
      }
      await tester.drag(find.byType(ListView).first, const Offset(0, -400));
      await tester.pumpAndSettle();
    }
  }

  Future<void> pumpScreen(WidgetTester tester, Widget child) async {
    await tester.binding.setSurfaceSize(const Size(420, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(child);
    await tester.pumpAndSettle();
  }

  testWidgets('the holding shows its value, facts and lots', (tester) async {
    await pumpScreen(
      tester,
      _app(
        X44Holding(
          gateway: const UnavailableHoldingDetailGateway(),
          holdingId: 'h-nvda',
          onBack: () {},
          view: holdingGoldenView(),
        ),
      ),
    );

    expect(find.text('NVDA'), findsOneWidget);
    expect(find.text('NVIDIA · Nasdaq · USD'), findsOneWidget);
    expect(find.text('NVDA · 158 shares'.toUpperCase()), findsOneWidget);
    expect(find.byType(AreaLineChart), findsOneWidget);

    await scrollTo(tester, find.text('INVESTED'));
    expect(find.text('INVESTED'), findsOneWidget);
    expect(find.text('UNREALISED'), findsOneWidget);

    await scrollTo(tester, find.text('Lots'));
    expect(find.text('Where the shares came from'), findsOneWidget);
    expect(find.text('Lots'), findsOneWidget);

    await scrollTo(tester, find.text('Technology'));
    expect(find.text('Technology'), findsOneWidget);
    expect(find.text('Brokerage'), findsOneWidget);
  });

  testWidgets('the event row carries the account and security', (tester) async {
    String? account;
    String? security;
    await pumpScreen(
      tester,
      _app(
        X44Holding(
          gateway: const UnavailableHoldingDetailGateway(),
          holdingId: 'h-nvda',
          onBack: () {},
          view: holdingGoldenView(),
          onAddEvent: (String accountId, String securityId) {
            account = accountId;
            security = securityId;
          },
        ),
      ),
    );

    await scrollTo(tester, find.text('Add a transaction'));
    await tester.tap(find.text('Add a transaction'));
    await tester.pumpAndSettle();

    expect(account, 'a-brokerage');
    expect(security, 's-nvda');
  });

  testWidgets('the period chips select another series', (tester) async {
    await pumpScreen(
      tester,
      _app(
        X44Holding(
          gateway: const UnavailableHoldingDetailGateway(),
          holdingId: 'h-nvda',
          onBack: () {},
          view: holdingGoldenView(),
        ),
      ),
    );
    expect(find.text('1Y'), findsOneWidget);

    await tester.tap(find.text('1D'));
    await tester.pumpAndSettle();

    expect(find.byType(AreaLineChart), findsOneWidget);
  });

  testWidgets('no price shows Missing and no line', (tester) async {
    await pumpScreen(
      tester,
      _app(
        X44Holding(
          gateway: const UnavailableHoldingDetailGateway(),
          holdingId: 'h-nvda',
          onBack: () {},
          view: _missingPriceView(),
        ),
      ),
    );

    expect(find.text('No price recorded'), findsOneWidget);
    expect(find.text('No price history recorded'), findsOneWidget);
    expect(find.text('Missing'), findsWidgets);
  });

  testWidgets('an unavailable holding says so', (tester) async {
    await pumpScreen(
      tester,
      _app(
        X44Holding(
          gateway: const UnavailableHoldingDetailGateway(),
          holdingId: 'h-nvda',
          onBack: () {},
        ),
      ),
    );

    expect(find.text('This holding is not available'), findsOneWidget);
  });

  testWidgets('the lots card names the cost method', (tester) async {
    await pumpScreen(
      tester,
      _app(
        X44Holding(
          gateway: const UnavailableHoldingDetailGateway(),
          holdingId: 'h-nvda',
          onBack: () {},
          view: holdingGoldenView(),
        ),
      ),
    );

    await scrollTo(tester, find.text('Vests'));
    expect(find.text('Vests'), findsOneWidget);
    expect(find.text('Purchase plan'), findsOneWidget);
    expect(
      find.textContaining('cost method is average cost'),
      findsOneWidget,
    );
  });

  testWidgets('a zero realised gain is a number, not Missing', (tester) async {
    await pumpScreen(
      tester,
      _app(
        X44Holding(
          gateway: const UnavailableHoldingDetailGateway(),
          holdingId: 'h-nvda',
          onBack: () {},
          view: holdingGoldenView(),
        ),
      ),
    );

    await scrollTo(tester, find.text('REALISED'));
    expect(find.text('REALISED'), findsOneWidget);
    expect(find.textContaining(r'$0'), findsWidgets);
  });
}
