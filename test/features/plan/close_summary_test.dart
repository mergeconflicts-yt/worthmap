// SPEC 6.9; SCREENS X71: the month summary.
//
// Kept is money in less spending; its share is over money in. A missing value
// stays Missing, never a zero.

import 'package:contour/core/dates.dart';
import 'package:contour/core/money.dart';
import 'package:contour/core/percent.dart';
import 'package:contour/features/plan/close_summary.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

const Currency usd = Currency.usd;

Money dollars(int whole) => Money.fromMinor(whole * 100, usd);
Percent points(String value) => Percent.fromPoints(Decimal.parse(value));

final LocalDate september = LocalDate(2026, 9, 1);

MonthSummary summary({
  Money? moneyIn,
  Money? spent,
  List<KeptMonth> earlier = const <KeptMonth>[],
  Money? netWorth,
  Money? change,
  Money? limit,
  SummaryCategory? largest,
}) =>
    prepareMonthSummary(
      month: september,
      currency: usd,
      moneyIn: moneyIn ?? dollars(8200),
      spent: spent ?? dollars(4320),
      previousKeptPercent: points('41'),
      earlierMonths: earlier,
      netWorth: netWorth ?? dollars(182332),
      netWorthChange: change ?? dollars(1710),
      limit: limit,
      largestCategory: largest,
      feesAndInterest: dollars(58),
    );

void main() {
  test('kept is money in less spending, with its share', () {
    final value = summary(limit: dollars(5200));
    expect(value.kept, dollars(3880));
    expect(value.keptPercent!.value.toStringAsFixed(1), '47.3');
    expect(value.limit, dollars(5200));
    expect(value.isMissing, isFalse);
  });

  test('a missing money in leaves kept and the share Missing', () {
    final value = prepareMonthSummary(
      month: september,
      currency: usd,
      moneyIn: null,
      spent: dollars(4320),
      previousKeptPercent: null,
      earlierMonths: const <KeptMonth>[],
      netWorth: null,
      netWorthChange: null,
      limit: null,
      largestCategory: null,
      feesAndInterest: null,
    );
    expect(value.kept, isNull);
    expect(value.keptPercent, isNull);
    expect(value.isMissing, isTrue);
  });

  test('zero money in leaves the share Missing', () {
    final value = summary(moneyIn: Money.zero(usd));
    expect(value.kept, isNotNull);
    expect(value.keptPercent, isNull);
  });

  test('the trend appends the close month to the earlier months', () {
    final value = summary(
      earlier: <KeptMonth>[
        KeptMonth(month: LocalDate(2026, 8, 1), kept: dollars(3410)),
        KeptMonth(month: LocalDate(2026, 7, 1)),
      ],
    );
    expect(value.trend, hasLength(3));
    expect(value.trend.first.kept, dollars(3410));
    expect(value.trend[1].kept, isNull);
    expect(value.trend.last.month, september);
    expect(value.trend.last.kept, dollars(3880));
  });

  test('the largest category is the highest spending', () {
    final value = summary();
    expect(value.largestCategory, isNull);

    final largest = largestCategoryOf(<SummaryCategory>[
      SummaryCategory(name: 'Rent', spent: dollars(1800)),
      SummaryCategory(name: 'Groceries', spent: dollars(620)),
    ]);
    expect(largest!.name, 'Rent');
    expect(largest.spent, dollars(1800));
  });

  test('kept share helpers follow SPEC 4.5', () {
    expect(keptOf(dollars(100), dollars(40)), dollars(60));
    expect(keptOf(null, dollars(40)), isNull);
    expect(
      keptShare(dollars(100), dollars(60))!.value.toStringAsFixed(1),
      '60.0',
    );
    expect(keptShare(Money.zero(usd), dollars(0)), isNull);
    expect(percentOf(Decimal.parse('0.25')).value.toStringAsFixed(0), '25');
  });
}
