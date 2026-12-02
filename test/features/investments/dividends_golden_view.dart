// X43f test fixture: the Appendix A dividends, in the shape of the screen.
//
// Received $410 in 2026, $505 in the last twelve months, $245 Expected for
// the next six months (Est.). Six holdings carry a dividend. Synthetic data
// only (AGENTS 3).

import 'package:contour/core/dates.dart';
import 'package:contour/core/money.dart';
import 'package:contour/domain/investments/dividends.dart';
import 'package:contour/features/investments/dividend_models.dart';
import 'package:decimal/decimal.dart';

const Currency dividendUsd = Currency.usd;

Money dividendMoney(int minor) => Money.fromMinor(minor, dividendUsd);

Decimal dividendFraction(String value) => Decimal.parse(value);

HoldingDividend _holding(
  String symbol,
  String name,
  int minor,
  String yieldFraction,
) =>
    HoldingDividend(
      symbol: symbol,
      name: name,
      dividends: dividendMoney(minor),
      invested: null,
      yieldOnCost: dividendFraction(yieldFraction),
    );

DividendsView dividendsGoldenView() {
  final months = <DividendMonth>[
    for (final entry in <(int, int, int?)>[
      (2026, 1, null),
      (2026, 2, 9500),
      (2026, 3, null),
      (2026, 4, null),
      (2026, 5, 9200),
      (2026, 6, 1000),
      (2026, 7, null),
      (2026, 8, null),
      (2026, 9, 9800),
      (2026, 10, 4000),
      (2026, 11, null),
      (2026, 12, 17000),
      (2027, 1, null),
      (2027, 2, 9500),
      (2027, 3, 4500),
      (2027, 4, null),
      (2027, 5, 9500),
      (2027, 6, 1000),
    ])
      DividendMonth(
        month: LocalDate(entry.$1, entry.$2, 1),
        state: entry.$1 == 2026
            ? DividendMonthState.received
            : DividendMonthState.expected,
        amount: entry.$3 == null ? null : dividendMoney(entry.$3!),
      ),
  ];
  return DividendsView(
    currency: dividendUsd,
    year: 2026,
    months: months,
    receivedThisYear: dividendMoney(41000),
    last12Months: dividendMoney(50500),
    expectedNext6Months: dividendMoney(24500),
    holdings: <HoldingDividend>[
      _holding('VTI', 'Vanguard Total Stock Market ETF', 18000, '0.007'),
      _holding('BND', 'Vanguard Total Bond Market ETF', 14000, '0.009'),
      _holding('JPM', 'JPMorgan Chase', 4000, '0.022'),
      _holding('JNJ', 'Johnson & Johnson', 3000, '0.014'),
      _holding('AAPL', 'Apple Inc.', 1000, '0.002'),
      _holding('0050', 'Yuanta Taiwan 50', 1000, '0.003'),
    ],
  );
}

DividendsView dividendsMissingView() => DividendsView(
      currency: dividendUsd,
      year: 2026,
      months: dividendsGoldenView().months,
      receivedThisYear: null,
      last12Months: null,
      expectedNext6Months: null,
      holdings: <HoldingDividend>[],
    );
