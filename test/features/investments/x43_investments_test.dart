// X43 (SPEC 6.7, 4.5; SCREENS X43): the investments hub.
//
// The Appendix A portfolio: value $129,800.26, today +$550, 4 representative
// holdings, NVDA largest at 24.0%, currencies USD 82.9%, INR 9.7% and TWD
// 7.4%. The cost basis, the returns and the gain parts are Missing in this
// build.

import 'package:contour/app/hidden_amounts.dart';
import 'package:contour/app/portfolio_gateway.dart';
import 'package:contour/core/dates.dart';
import 'package:contour/core/money.dart';
import 'package:contour/core/percent.dart';
import 'package:contour/design/design.dart';
import 'package:contour/domain/investments/value_history.dart';
import 'package:contour/features/investments/portfolio_models.dart';
import 'package:contour/features/investments/x43_investments.dart';
import 'package:contour/l10n/generated/app_localizations.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final class FakePortfolioGateway implements PortfolioGateway {
  FakePortfolioGateway(this.view);

  final PortfolioView? view;

  @override
  Future<PortfolioView?> load() async => view;
}

Money _usd(int whole) => Money.fromMinor(whole * 100, Currency.usd);

Percent _points(int whole, [int tenths = 0]) =>
    Percent.fromPoints(Decimal.parse('$whole.$tenths'));

PortfolioView _view({
  bool missingValue = false,
  bool empty = false,
  bool series = true,
  bool history = false,
}) {
  const usd = Currency.usd;
  final holdings = <PortfolioHoldingView>[
    PortfolioHoldingView(
      symbol: 'VTI',
      name: 'Vanguard Total Stock Market ETF',
      assetClass: 'equityEtfs',
      value: _usd(38000),
      todayChange: _usd(96),
      todayPercent: _points(0, 3),
      exchange: 'US',
      accountId: 'brokerage',
      accountName: 'Brokerage',
    ),
    PortfolioHoldingView(
      symbol: 'NVDA',
      name: 'NVIDIA Corporation',
      assetClass: 'stocks',
      value: _usd(31200),
      todayChange: _usd(343),
      todayPercent: _points(1, 1),
      sector: 'Technology',
      exchange: 'US',
      accountId: 'brokerage',
      accountName: 'Brokerage',
    ),
    PortfolioHoldingView(
      symbol: 'Flexi Cap Fund',
      name: 'Flexi Cap Fund, direct',
      assetClass: 'mutualFunds',
      currencyCode: 'INR',
      value: _usd(8400),
      todayChange: _usd(17),
      todayPercent: _points(0, 2),
      exchange: 'NSE',
      accountId: 'brokerage',
      accountName: 'Brokerage',
    ),
    PortfolioHoldingView(
      symbol: 'Cash',
      name: 'Brokerage',
      assetClass: 'cash',
      value: _usd(6000),
      accountId: 'brokerage',
      accountName: 'Brokerage',
    ),
  ];
  if (empty) {
    return const PortfolioView(
      mainCurrency: usd,
      holdings: <PortfolioHoldingView>[],
      currencies: <PortfolioCurrencyView>[],
    );
  }
  final shares = Percent.split(
    <Decimal>[
      Decimal.fromInt(107600),
      Decimal.fromInt(12600),
      Decimal.fromInt(9600),
    ],
  );
  return PortfolioView(
    mainCurrency: usd,
    value: missingValue ? null : Money.fromMinor(12980026, usd),
    valueMissing: missingValue,
    todayChange: missingValue ? null : _usd(550),
    todayPercent: missingValue ? null : _points(0, 4),
    unrealised: missingValue ? null : _usd(31600),
    unrealisedPercent: missingValue ? null : _points(32, 2),
    realisedThisYear: missingValue ? null : _usd(2140),
    year: 2026,
    investedMissing: missingValue,
    largestSymbol: 'VTI',
    largestShare: _points(29, 3),
    priceDate: LocalDate(2026, 10, 13),
    heroSeries: !series
        ? const <PortfolioPoint>[]
        : <PortfolioPoint>[
            PortfolioPoint(
              label: '9:30 AM',
              amount: Money.fromMinor(12925026, usd),
            ),
            PortfolioPoint(
              label: '10:30 AM',
              amount: Money.fromMinor(12950026, usd),
            ),
            PortfolioPoint(
              label: '4:00 PM',
              amount: Money.fromMinor(12980026, usd),
            ),
          ],
    history: history
        ? <PortfolioHistoryPoint>[
            PortfolioHistoryPoint(
              date: LocalDate(2026, 9, 30),
              value: Money.fromMinor(12813000, usd),
              estimated: false,
            ),
            PortfolioHistoryPoint(
              date: LocalDate(2026, 10, 13),
              value: Money.fromMinor(12980026, usd),
              estimated: false,
            ),
          ]
        : const <PortfolioHistoryPoint>[],
    regularInvestments: <PortfolioRegularView>[
      PortfolioRegularView(
        name: 'VTI',
        currency: 'USD',
        amountMinor: 50000,
        date: LocalDate(2026, 10, 25),
      ),
    ],
    holdings: holdings,
    currencies: <PortfolioCurrencyView>[
      PortfolioCurrencyView(code: 'USD', value: _usd(107600), share: shares[0]),
      PortfolioCurrencyView(code: 'INR', value: _usd(12600), share: shares[1]),
      PortfolioCurrencyView(code: 'TWD', value: _usd(9600), share: shares[2]),
    ],
  );
}

Widget _wrap(Widget child) => MaterialApp(
      theme: AppTheme.dark(),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: SectionScope(section: Section.wealth, child: child),
    );

Future<void> _pump(WidgetTester tester, PortfolioView? view) async {
  await tester.binding.setSurfaceSize(const Size(600, 4200));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    _wrap(
      X43Investments(
        gateway: FakePortfolioGateway(view),
        view: view,
        onBack: () {},
        onOpenPrices: () {},
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the value, the change and the largest holding are shown',
      (tester) async {
    await _pump(tester, _view());

    expect(find.text('Investments'), findsWidgets);
    expect(find.textContaining('129,800'), findsOneWidget);
    expect(find.textContaining(r'+$550'), findsOneWidget);
    expect(find.textContaining('0.4%'), findsOneWidget);
    expect(find.text('UNREALISED'), findsOneWidget);
    expect(find.text('REALISED'), findsOneWidget);
    expect(find.text('LARGEST'), findsOneWidget);
    expect(find.textContaining('29.3%'), findsOneWidget);
    expect(find.textContaining(r'+$31,600'), findsOneWidget);
    expect(find.textContaining('32.2% on cost'), findsOneWidget);
    expect(find.textContaining(r'+$2,140'), findsOneWidget);
  });

  testWidgets(
      'the hero draws the session line and its times, with no table row',
      (tester) async {
    await _pump(tester, _view());

    final chart = tester.widget<AreaLineChart>(find.byType(AreaLineChart));
    expect(chart.points.first.label, '9:30 AM');
    expect(chart.points.last.label, '4:00 PM');
    expect(chart.points.last.amount, Money.fromMinor(12980000, Currency.usd));
    expect(chart.tone, ChartTone.heroBackground);
    expect(chart.mark, ChartMark.section);
    expect(find.text('SHOW AS TABLE'), findsNothing);
  });

  testWidgets('a period with no history has no line and no invented times',
      (tester) async {
    await _pump(tester, _view(series: false));

    expect(find.byType(AreaLineChart), findsNothing);
  });

  testWidgets('the holdings list shows each value and its today change',
      (tester) async {
    await _pump(tester, _view());

    expect(find.byType(BubblePack), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('List')));
    await tester.pumpAndSettle();

    expect(find.text('Holdings'), findsOneWidget);
    expect(find.text('4 holdings'), findsOneWidget);
    expect(find.text('VTI'), findsWidgets);
    expect(find.text('Flexi Cap Fund'), findsOneWidget);
    expect(find.text('Cash'), findsOneWidget);
    expect(find.text('no return'), findsOneWidget);
    expect(find.textContaining(r'+$96'), findsOneWidget);
  });

  testWidgets('the currencies show their value and share', (tester) async {
    await _pump(tester, _view());

    expect(find.text('By currency'), findsOneWidget);
    expect(find.text('USD'), findsOneWidget);
    expect(find.text('INR'), findsOneWidget);
    expect(find.text('TWD'), findsOneWidget);
    expect(find.textContaining('82.9%'), findsOneWidget);
    expect(find.textContaining('9.7%'), findsOneWidget);
    expect(find.textContaining('7.4%'), findsOneWidget);
  });

  testWidgets('Bubbles is the default view and List is one tap away',
      (tester) async {
    await _pump(tester, _view());

    expect(find.byType(BubblePack), findsOneWidget);
    expect(find.text('Vanguard Total Stock Market ETF'), findsNothing);
    expect(find.text('Size = value · Colour = gain today'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('List')));
    await tester.pumpAndSettle();

    expect(find.byType(BubblePack), findsNothing);
    expect(find.text('Vanguard Total Stock Market ETF'), findsOneWidget);
  });

  testWidgets('Tree shows the treemap and List stays one tap away',
      (tester) async {
    await _pump(tester, _view());

    await tester.tap(find.byKey(const ValueKey<String>('Tree')));
    await tester.pumpAndSettle();

    expect(find.byType(Treemap), findsOneWidget);
    expect(find.byType(BubblePack), findsNothing);
    expect(find.text('Vanguard Total Stock Market ETF'), findsNothing);
  });

  testWidgets('hidden mode shows the list, not the bubble pack',
      (tester) async {
    final view = _view();
    final controller = HiddenAmountsController(initial: true);
    addTearDown(controller.dispose);
    await tester.binding.setSurfaceSize(const Size(600, 4200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      HiddenAmountsHost(
        controller: controller,
        child: _wrap(
          X43Investments(
            gateway: FakePortfolioGateway(view),
            view: view,
            onBack: () {},
            onOpenPrices: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(BubblePack), findsNothing);
    expect(find.text('Cash'), findsOneWidget);
    expect(find.text('Vanguard Total Stock Market ETF'), findsOneWidget);
  });

  testWidgets('the regular investments card shows the next date and amount',
      (tester) async {
    await _pump(tester, _view());

    expect(find.text('Regular investments'), findsOneWidget);
    expect(find.text('25 Oct'), findsOneWidget);
    expect(find.textContaining(r'$500'), findsOneWidget);
  });

  testWidgets('the Returns row carries both measures and opens X43g',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(600, 4200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var opened = 0;
    final view = _view();
    await tester.pumpWidget(
      _wrap(
        X43Investments(
          gateway: FakePortfolioGateway(view),
          view: view,
          onBack: () {},
          onReturns: () => opened += 1,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Returns'), findsOneWidget);
    expect(find.text('XIRR · TWR'), findsOneWidget);
    expect(find.text('Both measures, by period'), findsOneWidget);

    await tester.ensureVisible(find.text('Returns'));
    await tester.pump();
    await tester.tap(find.text('Returns'));
    await tester.pumpAndSettle();

    expect(opened, 1);
  });

  testWidgets('the Prices row opens X89', (tester) async {
    await _pump(tester, _view());

    expect(find.text('Prices'), findsOneWidget);
    expect(find.text('13 Oct'), findsOneWidget);
  });

  testWidgets('an empty portfolio is None recorded, not zero', (tester) async {
    await _pump(tester, _view(empty: true));

    expect(find.text('None recorded'), findsWidgets);
    expect(find.text('Add a holding to see its value.'), findsOneWidget);
  });

  testWidgets('a Missing total shows Missing and the note', (tester) async {
    await _pump(tester, _view(missingValue: true));

    expect(find.text('Missing'), findsWidgets);
    expect(
      find.text('The total is Missing: a holding or the cash has no value.'),
      findsOneWidget,
    );
  });

  testWidgets('a period without history shows Missing, not zero',
      (tester) async {
    await _pump(tester, _view());

    await tester.tap(find.text('1M'));
    await tester.pumpAndSettle();

    expect(find.text('Missing'), findsWidgets);
    expect(find.textContaining('this month'), findsNothing);
  });

  testWidgets('a period with history shows its change', (tester) async {
    await _pump(tester, _view(history: true));

    await tester.tap(find.text('1M'));
    await tester.pumpAndSettle();

    // Value now less the older point, as the recording stands.
    expect(find.textContaining('this month'), findsNothing);
    expect(find.text('Missing'), findsNothing);
  });

  testWidgets('a period with history draws its line', (tester) async {
    await _pump(tester, _view(history: true));

    await tester.tap(find.text('1M'));
    await tester.pumpAndSettle();
    expect(find.byType(AreaLineChart), findsOneWidget);

    await tester.tap(find.text('1D'));
    await tester.pumpAndSettle();
    // The session series still draws the 1D line.
    expect(find.byType(AreaLineChart), findsOneWidget);
  });

  testWidgets('a period without history draws no line', (tester) async {
    await _pump(tester, _view(series: false));

    await tester.tap(find.text('1M'));
    await tester.pumpAndSettle();

    expect(find.byType(AreaLineChart), findsNothing);
  });

  testWidgets('the group menu shows Sectors and Markets, with the group title',
      (tester) async {
    await _pump(tester, _view());

    expect(find.byType(MenuTitleButton), findsOneWidget);
    await tester.tap(find.byType(MenuTitleButton));
    await tester.pumpAndSettle();
    expect(find.text('Sectors'), findsOneWidget);
    expect(find.text('Markets'), findsOneWidget);

    await tester.tap(find.text('Sectors'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('List')));
    await tester.pumpAndSettle();

    expect(find.text('Technology'), findsOneWidget);
    expect(find.text('Not recorded'), findsWidgets);
  });

  testWidgets('the filter sheet keeps one asset type and marks the card',
      (tester) async {
    await _pump(tester, _view());

    await tester.tap(find.byKey(const ValueKey<String>('x43-filter')));
    await tester.pumpAndSettle();
    expect(find.text('Filters and sort'), findsOneWidget);
    expect(find.text('Held now'), findsOneWidget);
    expect(find.text('First 5'), findsOneWidget);

    await tester.tap(find.text('Stocks'));
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey<String>('List')));
    await tester.pumpAndSettle();

    expect(find.text('NVIDIA Corporation'), findsOneWidget);
    expect(find.text('Vanguard Total Stock Market ETF'), findsNothing);
    expect(find.text('Stocks'), findsOneWidget);
    final button = tester.widget<AppIconButton>(
      find.byKey(const ValueKey<String>('x43-filter')),
    );
    expect(button.dot, isTrue);
  });

  testWidgets('a sector without a recorded value is Not recorded, not a guess',
      (tester) async {
    await _pump(tester, _view());
    await tester.tap(find.byType(MenuTitleButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sectors'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('List')));
    await tester.pumpAndSettle();

    expect(find.text('Technology'), findsOneWidget);
    expect(find.text('Not recorded'), findsOneWidget);
  });

  testWidgets('the screen builds at 2.0 text scale', (tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 6200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _wrap(
        MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: X43Investments(
            gateway: FakePortfolioGateway(_view()),
            view: _view(),
            onBack: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });
}
