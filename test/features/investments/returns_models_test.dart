// P4-17 (SPEC 4.5, 13.12; SCREENS X43g): the prepared Returns view.
import 'package:contour/core/dates.dart';
import 'package:contour/core/money.dart';
import 'package:contour/domain/returns/returns.dart';
import 'package:contour/features/investments/returns_models.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

const Currency usd = Currency.usd;

void main() {
  test('F11-B through the view: 100 to 121 over 730 days', () {
    final view = prepareReturnsView(
      currency: usd,
      requests: <ReturnsPeriod, ReturnsRequest>{
        ReturnsPeriod.oneYear: ReturnsRequest(
          start: LocalDate(2025, 1, 1),
          end: LocalDate(2027, 1, 1),
          currency: usd,
          openingValue: Money.fromMinor(10000, usd),
          closingValue: Money.fromMinor(12100, usd),
        ),
      },
    );

    final result = view.rowFor(ReturnsPeriod.oneYear).result!;
    expect(result.days, 730);
    _expectPoints(result.cumulativeTwr, '21');
    _expectPoints(result.annualisedTwr, '10');
    _expectPoints(result.moneyWeighted, '10');
    expect(result.moneyWeightedBasis, MoneyWeightedBasis.xirr);
  });

  test('every period keeps a row; an absent request is Missing', () {
    final view = prepareReturnsView(
      currency: usd,
      requests: const <ReturnsPeriod, ReturnsRequest>{},
    );

    expect(view.rows, hasLength(5));
    expect(view.selected, ReturnsPeriod.oneYear);
    for (final row in view.rows) {
      expect(row.result, isNull, reason: '${row.period}');
    }
    expect(view.hasMissing, isTrue);
    expect(view.rowFor(ReturnsPeriod.fiveYears).result, isNull);
  });

  test('a period under one year reports the period return, not XIRR', () {
    final view = prepareReturnsView(
      currency: usd,
      requests: <ReturnsPeriod, ReturnsRequest>{
        ReturnsPeriod.oneMonth: ReturnsRequest(
          start: LocalDate(2026, 11, 1),
          end: LocalDate(2026, 12, 1),
          currency: usd,
          openingValue: Money.fromMinor(100000, usd),
          closingValue: Money.fromMinor(104100, usd),
        ),
      },
    );

    final result = view.rowFor(ReturnsPeriod.oneMonth).result!;
    expect(result.moneyWeightedBasis, MoneyWeightedBasis.periodReturn);
    expect(result.annualisedTwr, isA<NotAvailableReturn>());
    _expectPoints(result.cumulativeTwr, '4.1');
    _expectPoints(result.moneyWeighted, '4.1');
  });

  test('select keeps the rows and changes the chosen period', () {
    final view = ReturnsView.empty(usd).select(ReturnsPeriod.threeYears);
    expect(view.selected, ReturnsPeriod.threeYears);
    expect(view.rows, hasLength(5));
  });

  test('an empty view has five Missing rows in chip order', () {
    final view = ReturnsView.empty(usd);
    expect(
      view.rows.map((row) => row.period),
      ReturnsPeriod.values,
    );
    expect(view.hasMissing, isTrue);
  });
}

void _expectPoints(ReturnValue value, String points) {
  expect(value, isA<AvailableReturn>());
  final actual = (value as AvailableReturn).percent.value;
  final expected = Decimal.parse(points);
  expect(
    (actual - expected).abs() <= Decimal.parse('0.01'),
    isTrue,
    reason: 'expected $points points, got $actual',
  );
}
