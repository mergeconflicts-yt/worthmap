// X89 (SPEC 4.9; SCREENS X89): the offline price state.
//
// The Appendix A cut-off two days after the last price: the banner, the
// estimated value $128,940, 12 holdings and Today Missing. Never +$0.

import 'package:contour/app/hidden_amounts.dart';
import 'package:contour/app/portfolio_gateway.dart';
import 'package:contour/core/dates.dart';
import 'package:contour/core/money.dart';
import 'package:contour/core/percent.dart';
import 'package:contour/design/design.dart';
import 'package:contour/features/investments/portfolio_models.dart';
import 'package:contour/features/investments/x89_offline_prices.dart';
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

PortfolioView _view({bool noPrice = false, int held = 12}) => PortfolioView(
      mainCurrency: Currency.usd,
      value: Money.fromMinor(12894000, Currency.usd),
      valueEstimated: true,
      priceDate: noPrice ? null : LocalDate(2026, 10, 11),
      holdings: <PortfolioHoldingView>[
        for (var i = 0; i < held; i++)
          PortfolioHoldingView(
            symbol: 'S$i',
            name: 'Security $i',
            assetClass: 'stocks',
            value: Money.fromMinor(1074500, Currency.usd),
          ),
      ],
      currencies: <PortfolioCurrencyView>[
        PortfolioCurrencyView(
          code: 'USD',
          value: Money.fromMinor(12894000, Currency.usd),
          share: Percent.fromPoints(Decimal.fromInt(100)),
        ),
      ],
    );

Widget _wrap(Widget child) => MaterialApp(
      theme: AppTheme.dark(),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: SectionScope(section: Section.wealth, child: child),
    );

Future<void> _pump(WidgetTester tester, PortfolioView? view) async {
  await tester.binding.setSurfaceSize(const Size(600, 2200));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    _wrap(
      X89OfflinePrices(
        gateway: FakePortfolioGateway(view),
        today: LocalDate(2026, 10, 13),
        view: view,
        onBack: () {},
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the banner, the estimated value and the facts are shown',
      (tester) async {
    await _pump(tester, _view());

    expect(find.text('Prices from 2 days ago.'), findsOneWidget);
    expect(
      find.text('You are offline. Values use the last prices.'),
      findsOneWidget,
    );
    expect(find.textContaining('128,940'), findsOneWidget);
    expect(find.text('Est.'), findsWidgets);
    expect(find.text('Last prices: 11 Oct'), findsOneWidget);
    expect(find.text('Holdings'), findsOneWidget);
    expect(find.text('valued at last prices'), findsOneWidget);
    expect(find.text('12'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('no prices today'), findsOneWidget);
    expect(find.text('Missing'), findsOneWidget);
    expect(find.text('Manual prices'), findsOneWidget);
    expect(find.text('None scheduled'), findsOneWidget);
  });

  testWidgets(r'today is Missing, never +$0', (tester) async {
    await _pump(tester, _view());

    expect(find.textContaining(r'+$0'), findsNothing);
    expect(find.textContaining('0.0%'), findsNothing);
  });

  testWidgets('hidden mode masks the value', (tester) async {
    final view = _view();
    final controller = HiddenAmountsController(initial: true);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      HiddenAmountsHost(
        controller: controller,
        child: _wrap(
          X89OfflinePrices(
            gateway: FakePortfolioGateway(view),
            today: LocalDate(2026, 10, 13),
            view: view,
            onBack: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('128,940'), findsNothing);
    expect(find.textContaining('·····'), findsWidgets);
  });

  testWidgets('no price date says No prices recorded', (tester) async {
    await _pump(tester, _view(noPrice: true));
    expect(find.text('No prices recorded'), findsOneWidget);
  });

  testWidgets('an unavailable read shows the note', (tester) async {
    await _pump(tester, null);

    expect(
      find.text('Prices are not available in this build.'),
      findsOneWidget,
    );
  });
}
