// X10 test double: one fixed summary.
import 'package:contour/core/dates.dart';
import 'package:contour/core/money.dart';
import 'package:contour/core/percent.dart';
import 'package:contour/features/home/home_models.dart';
import 'package:contour/features/plan/close_summary.dart';
import 'package:decimal/decimal.dart';

final class FakeHomeGateway implements HomeGateway {
  const FakeHomeGateway({this.summary});

  final HomeSummary? summary;

  @override
  Future<HomeSummary> load() async => summary ?? demoSummary;
}

final HomeSummary demoSummary = HomeSummary(
  currencyCode: 'USD',
  month: LocalDate(2026, 10, 1),
  // SCREENS X10 card 3: the close row opens X70 until the month is closed.
  closeMonth: LocalDate(2026, 9, 1),
  netWorthMinor: 18782200,
  netWorthChangeMinor: 1690000,
  netWorthTarget: HomeNetWorthTarget(
    amountMinor: 100000000,
    date: LocalDate(2040, 12, 1),
    share: Percent.fromPoints(Decimal.parse('18.8')),
  ),
  netWorthSeries: <HomeSeriesPoint>[
    for (var i = 0; i < 12; i++)
      HomeSeriesPoint(
        month: LocalDate(
          2025 + ((10 + i) ~/ 12),
          ((10 + i) % 12) + 1,
          1,
        ),
        amountMinor: 17092200 + i * 153636,
      ),
  ],
  cashMinor: 2145000,
  cardOwedMinor: 124000,
  cardName: 'Visa card',
  cardAccountId: 'card-1',
  investmentsMinor: 12980000,
  investmentsTodayMinor: 55000,
  subscriptionsMonthlyMinor: 2898,
  moneyInMinor: 820000,
  spentMinor: 394000,
  limitMinor: 520000,
  used: Percent.fromPoints(Decimal.fromInt(76)),
  monthGone: Percent.fromPoints(Decimal.fromInt(42)),
  monthDay: 13,
  monthDays: 31,
  inboxCount: 12,
  repeatingCount: 7,
  accountCount: 4,
  cashAccounts: const <HomeCashAccount>[
    HomeCashAccount(
      id: 'account-1',
      name: 'Checking',
      institution: 'First Bank',
      balanceMinor: 645000,
    ),
    HomeCashAccount(
      id: 'account-2',
      name: 'Savings',
      institution: 'Harbor Bank',
      balanceMinor: 1500000,
    ),
  ],
  upcoming: <HomeUpcomingItem>[
    HomeUpcomingItem(
      date: LocalDate(2026, 10, 18),
      name: 'Netflix',
      amountMinor: -1799,
      currencyCode: 'USD',
      kind: 'subscription',
    ),
    HomeUpcomingItem(
      date: LocalDate(2026, 10, 20),
      name: 'Phone',
      amountMinor: -4500,
      currencyCode: 'USD',
      kind: 'bill',
    ),
    HomeUpcomingItem(
      date: LocalDate(2026, 10, 22),
      name: 'Visa card',
      amountMinor: -124000,
      currencyCode: 'USD',
      kind: 'card',
    ),
    HomeUpcomingItem(
      date: LocalDate(2026, 10, 25),
      name: 'Monthly investment',
      amountMinor: -50000,
      currencyCode: 'USD',
      kind: 'investment',
    ),
    HomeUpcomingItem(
      date: LocalDate(2026, 10, 28),
      name: 'Health insurance',
      amountMinor: -21000,
      currencyCode: 'USD',
      kind: 'insurance',
    ),
    HomeUpcomingItem(
      date: LocalDate(2026, 10, 30),
      name: 'Car loan EMI',
      amountMinor: -42000,
      currencyCode: 'USD',
      kind: 'loan',
    ),
  ],
  incomeSplit: const HomeIncomeSplit(
    moneyInMinor: 820000,
    needsMinor: 289000,
    wantsMinor: 105000,
    unclassifiedMinor: 0,
    investedMinor: 0,
    inCashMinor: 426000,
    currencyCode: 'USD',
  ),
);

/// X11: the first days of October 2026, with the September close month.
final HomeSummary demoFirstDaysSummary = HomeSummary(
  currencyCode: 'USD',
  month: LocalDate(2026, 10, 1),
  monthDay: 2,
  monthDays: 31,
  inboxCount: 4,
  repeatingCount: 7,
  accountCount: 9,
  netWorthMinor: 18233200,
  // The change matches the series, so the hero label and the line agree.
  netWorthChangeMinor: 1333200,
  netWorthSeries: <HomeSeriesPoint>[
    for (var i = 0; i < 12; i++)
      HomeSeriesPoint(
        month: LocalDate(
          2025 + ((10 + i) ~/ 12),
          ((10 + i) % 12) + 1,
          1,
        ),
        amountMinor: 16900000 + i * 111000,
      ),
  ],
  cashMinor: 2619000,
  moneyInMinor: 820000,
  spentMinor: 190000,
  limitMinor: 520000,
  used: Percent.fromPoints(Decimal.fromInt(37)),
  monthGone: Percent.fromPoints(Decimal.fromInt(6)),
  closeMonth: LocalDate(2026, 9, 1),
  upcoming: <HomeUpcomingItem>[
    HomeUpcomingItem(
      date: LocalDate(2026, 10, 9),
      name: 'Spotify',
      amountMinor: -1099,
      currencyCode: 'USD',
      kind: 'subscription',
    ),
    HomeUpcomingItem(
      date: LocalDate(2026, 10, 18),
      name: 'Netflix',
      amountMinor: -1799,
      currencyCode: 'USD',
      kind: 'subscription',
    ),
  ],
  monthSummary: MonthSummary(
    month: LocalDate(2026, 9, 1),
    currency: Currency.usd,
    moneyIn: Money.fromMinor(820000, Currency.usd),
    spent: Money.fromMinor(432000, Currency.usd),
    kept: Money.fromMinor(388000, Currency.usd),
    keptPercent: Percent.fromPoints(Decimal.parse('47.3')),
    previousKeptPercent: Percent.fromPoints(Decimal.fromInt(41)),
    trend: const <KeptMonth>[],
    netWorth: Money.fromMinor(18233200, Currency.usd),
    netWorthChange: null,
    limit: Money.fromMinor(520000, Currency.usd),
    largestCategory: null,
    feesAndInterest: null,
  ),
);

/// X11: the same first days after the close is saved.
final HomeSummary demoClosedMonthSummary = HomeSummary(
  currencyCode: 'USD',
  month: LocalDate(2026, 10, 1),
  monthDay: 2,
  monthDays: 31,
  inboxCount: 4,
  repeatingCount: 7,
  accountCount: 9,
  netWorthMinor: 18233200,
  netWorthSeries: const <HomeSeriesPoint>[],
  upcoming: const <HomeUpcomingItem>[],
  cashMinor: 2619000,
  closeMonth: LocalDate(2026, 9, 1),
  closeSaved: true,
  monthSummary: demoFirstDaysSummary.monthSummary,
);
