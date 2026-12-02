// Appendix A portfolio (SPEC 6.7; SCREENS X43) for the X43 goldens.
//
// Value $129,800.26, today +$550 (+0.4%), 12 holdings, NVDA largest at 24.0%,
// currencies USD 82.9%, INR 9.7% and TWD 7.4%. The cost basis and the returns
// are Missing in this build, as on the screen.

import 'package:contour/core/dates.dart';
import 'package:contour/core/money.dart';
import 'package:contour/core/percent.dart';
import 'package:contour/domain/investments/value_history.dart';
import 'package:contour/features/investments/portfolio_models.dart';
import 'package:decimal/decimal.dart';

Money _usd(int whole) => Money.fromMinor(whole * 100, Currency.usd);

Percent _points(String points) => Percent.fromPoints(Decimal.parse(points));

PortfolioView portfolioGoldenView() {
  const usd = Currency.usd;
  final shares = Percent.split(
    <Decimal>[
      Decimal.fromInt(107600),
      Decimal.fromInt(12600),
      Decimal.fromInt(9600),
    ],
  );
  return PortfolioView(
    mainCurrency: usd,
    value: Money.fromMinor(12980026, usd),
    todayChange: _usd(550),
    todayPercent: _points('0.4'),
    unrealised: Money.fromMinor(3160026, Currency.usd),
    unrealisedPercent: _points('32.2'),
    realisedThisYear: Money.fromMinor(214000, Currency.usd),
    year: 2026,
    investedMissing: false,
    largestSymbol: 'VTI',
    largestShare: _points('29.3'),
    priceDate: LocalDate(2026, 10, 13),
    heroSeries: <PortfolioPoint>[
      PortfolioPoint(label: '9:30 AM', amount: Money.fromMinor(12925026, usd)),
      PortfolioPoint(label: '10:30 AM', amount: Money.fromMinor(12938026, usd)),
      PortfolioPoint(label: '11:30 AM', amount: Money.fromMinor(12931026, usd)),
      PortfolioPoint(label: '12:30 PM', amount: Money.fromMinor(12952026, usd)),
      PortfolioPoint(label: '1:30 PM', amount: Money.fromMinor(12947026, usd)),
      PortfolioPoint(label: '2:30 PM', amount: Money.fromMinor(12964026, usd)),
      PortfolioPoint(label: '3:30 PM', amount: Money.fromMinor(12972026, usd)),
      PortfolioPoint(label: '4:00 PM', amount: Money.fromMinor(12980026, usd)),
    ],
    history: <PortfolioHistoryPoint>[
      PortfolioHistoryPoint(
        date: LocalDate(2025, 10, 31),
        value: Money.fromMinor(10942000, usd),
        estimated: false,
      ),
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
    ],
    regularInvestments: <PortfolioRegularView>[
      PortfolioRegularView(
        name: 'VTI',
        currency: 'USD',
        amountMinor: 50000,
        date: LocalDate(2026, 10, 25),
      ),
    ],
    holdings: <PortfolioHoldingView>[
      PortfolioHoldingView(
        symbol: 'VTI',
        name: 'Vanguard Total Stock Market ETF',
        assetClass: 'equityEtfs',
        value: _usd(38000),
        todayChange: _usd(96),
        todayPercent: _points('0.3'),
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
        todayPercent: _points('1.1'),
        exchange: 'US',
        sector: 'Technology',
        accountId: 'brokerage',
        accountName: 'Brokerage',
      ),
      PortfolioHoldingView(
        symbol: 'BND',
        name: 'Vanguard Total Bond Market ETF',
        assetClass: 'bonds',
        value: _usd(15000),
        todayChange: _usd(15),
        todayPercent: _points('0.1'),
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
        todayPercent: _points('0.2'),
        exchange: 'NSE',
        accountId: 'brokerage',
        accountName: 'Brokerage',
      ),
      PortfolioHoldingView(
        symbol: 'AAPL',
        name: 'Apple Inc.',
        assetClass: 'stocks',
        value: _usd(7600),
        todayChange: _usd(30),
        todayPercent: _points('0.4'),
        exchange: 'US',
        sector: 'Technology',
        accountId: 'brokerage',
        accountName: 'Brokerage',
      ),
      PortfolioHoldingView(
        symbol: '0050',
        name: 'Taiwan 50 ETF',
        assetClass: 'equityEtfs',
        currencyCode: 'TWD',
        value: _usd(6000),
        todayChange: _usd(30),
        todayPercent: _points('0.5'),
        exchange: 'TWSE',
        accountId: 'brokerage',
        accountName: 'Brokerage',
      ),
      PortfolioHoldingView(
        symbol: 'Cash',
        name: 'Brokerage',
        assetClass: 'cash',
        value: _usd(6000),
        exchange: '',
        accountId: 'brokerage',
        accountName: 'Brokerage',
      ),
      PortfolioHoldingView(
        symbol: 'GLD',
        name: 'SPDR Gold Shares',
        assetClass: 'gold',
        value: _usd(4800),
        todayChange: _usd(-14),
        todayPercent: _points('-0.3'),
        exchange: 'US',
        accountId: 'brokerage',
        accountName: 'Brokerage',
      ),
      PortfolioHoldingView(
        symbol: 'Nifty 50 ETF',
        name: 'Nifty 50 ETF',
        assetClass: 'equityEtfs',
        currencyCode: 'INR',
        value: _usd(4200),
        todayChange: _usd(13),
        todayPercent: _points('0.3'),
        exchange: 'NSE',
        accountId: 'brokerage',
        accountName: 'Brokerage',
      ),
      PortfolioHoldingView(
        symbol: 'TSMC',
        name: 'Taiwan Semiconductor',
        assetClass: 'stocks',
        currencyCode: 'TWD',
        value: _usd(3600),
        todayChange: _usd(25),
        todayPercent: _points('0.7'),
        exchange: 'TWSE',
        sector: 'Technology',
        accountId: 'brokerage',
        accountName: 'Brokerage',
      ),
      PortfolioHoldingView(
        symbol: 'JPM',
        name: 'JPMorgan Chase & Co.',
        assetClass: 'stocks',
        value: _usd(2600),
        todayChange: _usd(-10),
        todayPercent: _points('-0.4'),
        exchange: 'US',
        sector: 'Financials',
        accountId: 'brokerage',
        accountName: 'Brokerage',
      ),
      PortfolioHoldingView(
        symbol: 'JNJ',
        name: 'Johnson & Johnson',
        assetClass: 'stocks',
        value: _usd(2400),
        todayChange: _usd(5),
        todayPercent: _points('0.2'),
        exchange: 'US',
        sector: 'Health care',
        accountId: 'brokerage',
        accountName: 'Brokerage',
      ),
    ],
    currencies: <PortfolioCurrencyView>[
      PortfolioCurrencyView(code: 'USD', value: _usd(107600), share: shares[0]),
      PortfolioCurrencyView(code: 'INR', value: _usd(12600), share: shares[1]),
      PortfolioCurrencyView(code: 'TWD', value: _usd(9600), share: shares[2]),
    ],
  );
}

/// X89: the same portfolio two days after its last price.
PortfolioView offlinePricesGoldenView() => PortfolioView(
      mainCurrency: Currency.usd,
      value: Money.fromMinor(12894000, Currency.usd),
      valueEstimated: true,
      priceDate: LocalDate(2026, 10, 11),
      holdings: portfolioGoldenView().holdings,
      currencies: portfolioGoldenView().currencies,
    );
