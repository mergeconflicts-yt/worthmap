// SPEC 6.9; DECISIONS `CLOSE-SUMMARY-READ`: the close summary read.
//
// Every request names the close month's last day. The summary keeps the month
// figures, the six-month trend and the previous kept share.

import 'package:contour/app/close_summary_gateway.dart';
import 'package:contour/core/dates.dart';
import 'package:contour/features/spending/spending_models.dart';
import 'package:contour/features/wealth/wealth_models.dart';
import 'package:flutter_test/flutter_test.dart';

final LocalDate today = LocalDate(2026, 12, 2);
final LocalDate november = LocalDate(2026, 11, 1);

LocalDate lastMonth(LocalDate today) {
  final total = today.year * 12 + (today.month - 1) - 1;
  return LocalDate(total ~/ 12, total % 12 + 1, 1);
}

final class RecordingSpending implements SpendingGateway {
  RecordingSpending({this.fail = false});

  final bool fail;
  final List<LocalDate?> dates = <LocalDate?>[];

  final Map<int, int> moneyInByMonth = <int, int>{
    6: 790000,
    7: 800000,
    8: 810000,
    9: 820000,
    10: 832000,
    11: 820000,
  };
  final Map<int, int> spentByMonth = <int, int>{
    6: 490000,
    7: 448000,
    8: 518000,
    9: 476000,
    10: 491000,
    11: 432000,
  };

  @override
  Future<SpendingView> loadSpending(
    SpendingPeriod period, {
    LocalDate? asOf,
  }) async {
    if (fail) {
      throw const SpendingError(SpendingErrorCode.loadFailed);
    }
    dates.add(asOf);
    final month = asOf!.month;
    return SpendingView(
      period: period,
      rangeStart: LocalDate(asOf.year, asOf.month, 1),
      rangeEnd: asOf,
      month: LocalDate(asOf.year, asOf.month, 1),
      currencyCode: 'USD',
      partial: false,
      moneyOutMinor: spentByMonth[month],
      limitMinor: 520000,
      leftMinor: null,
      used: null,
      sameDaysPreviousMinor: null,
      monthGone: null,
      monthDay: 1,
      monthDays: 30,
      categories: const <SpendingCategoryView>[
        SpendingCategoryView(
          id: 'rent',
          name: 'Rent',
          amountMinor: 180000,
          currencyCode: 'USD',
        ),
        SpendingCategoryView(
          id: 'food',
          name: 'Groceries',
          amountMinor: 62000,
          currencyCode: 'USD',
        ),
      ],
      buckets: const <SpendingBucketView>[],
    );
  }

  @override
  Future<MoneyInView> loadMoneyIn(
    SpendingPeriod period, {
    LocalDate? asOf,
  }) async {
    if (fail) {
      throw const SpendingError(SpendingErrorCode.loadFailed);
    }
    return MoneyInView(
      period: period,
      rangeStart: LocalDate(asOf!.year, asOf.month, 1),
      rangeEnd: asOf,
      currencyCode: 'USD',
      amountMinor: moneyInByMonth[asOf.month],
      count: 1,
      buckets: const <SpendingBucketView>[],
    );
  }

  @override
  Future<SpendingRowsView> loadRows() async =>
      throw const SpendingError(SpendingErrorCode.notWired);

  @override
  Future<LimitsView> loadLimits() async =>
      throw const SpendingError(SpendingErrorCode.notWired);

  @override
  Future<void> saveLimits(Map<String, int> limits) async {}
}

final class FixedWealth implements WealthGateway {
  const FixedWealth();

  @override
  Future<WealthView> load(WealthPeriod period, {LocalDate? asOf}) async =>
      WealthView(
        currencyCode: 'USD',
        today: asOf ?? today,
        period: period,
        netWorthMinor: 18233200,
        changeMinor: 171000,
        changeShare: null,
        points: const <WealthPoint>[],
        ownMinor: null,
        oweMinor: null,
        ownTypes: const <WealthType>[],
        oweTypes: const <WealthType>[],
        accountCount: 0,
        inboxCount: 0,
      );
}

void main() {
  test('the close month is read at its last day', () async {
    final spending = RecordingSpending();
    final gateway = SqlCloseSummaryGateway(
      spending: spending,
      wealth: const FixedWealth(),
      today: () => today,
      closeMonth: lastMonth,
    );

    final summary = await gateway.load();

    expect(summary, isNotNull);
    expect(spending.dates.first, LocalDate(2026, 11, 30));
    expect(summary!.month, november);
    expect(summary.moneyIn!.minor, 820000);
    expect(summary.spent!.minor, 432000);
    expect(summary.kept!.minor, 388000);
    expect(summary.keptPercent!.value.toStringAsFixed(1), '47.3');
    expect(summary.netWorth!.minor, 18233200);
    expect(summary.limit!.minor, 520000);
    expect(summary.largestCategory!.name, 'Rent');
    expect(summary.feesAndInterest, isNull);
  });

  test('the trend holds six months and the previous kept share', () async {
    final gateway = SqlCloseSummaryGateway(
      spending: RecordingSpending(),
      wealth: const FixedWealth(),
      today: () => today,
      closeMonth: lastMonth,
    );

    final summary = await gateway.load();

    expect(summary!.trend, hasLength(6));
    expect(summary.trend.first.month, LocalDate(2026, 6, 1));
    expect(summary.trend.last.month, november);
    expect(summary.trend.last.kept!.minor, 388000);
    // October: 8320 − 4910 = 3410 of 8320 = 41.0%.
    expect(summary.previousKeptPercent!.value.toStringAsFixed(1), '41.0');
  });

  test('a failing port gives no summary', () async {
    final gateway = SqlCloseSummaryGateway(
      spending: RecordingSpending(fail: true),
      wealth: const FixedWealth(),
      today: () => today,
      closeMonth: lastMonth,
    );

    expect(await gateway.load(), isNull);
  });
}
