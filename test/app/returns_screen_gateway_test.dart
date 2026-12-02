// SPEC 4.5, 13.12; SCREENS X43g; DECISIONS `X43-PERIOD-HISTORY`: the prepared
// Returns requests.
//
// The period's own dates, values and flows. A deposit is not a return, and a
// period with no opening value has no row.

import 'package:contour/app/returns_screen_gateway.dart';
import 'package:contour/core/dates.dart';
import 'package:contour/core/money.dart';
import 'package:contour/domain/investments/value_history.dart';
import 'package:contour/domain/returns/returns.dart';
import 'package:contour/features/investments/returns_models.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

const Currency _usd = Currency.usd;

PortfolioHistoryPoint _point(LocalDate date, int? minor) =>
    PortfolioHistoryPoint(
      date: date,
      value: minor == null ? null : Money.fromMinor(minor, _usd),
      estimated: false,
    );

List<PortfolioHistoryPoint> _points() => <PortfolioHistoryPoint>[
      _point(LocalDate(2025, 10, 31), 110000),
      _point(LocalDate(2026, 9, 30), 100000),
      _point(LocalDate(2026, 10, 13), 150000),
    ];

void main() {
  test('a deposit is not a return', () {
    // The flow date has its own point, as the read records it.
    final points = <PortfolioHistoryPoint>[
      _point(LocalDate(2026, 9, 30), 100000),
      _point(LocalDate(2026, 10, 2), 100000),
      _point(LocalDate(2026, 10, 13), 150000),
    ];
    final request = returnsRequestFor(
      period: ReturnsPeriod.oneMonth,
      points: points,
      flows: <ReturnFlow>[
        ReturnFlow(
          date: LocalDate(2026, 10, 2),
          amount: Money.fromMinor(-50000, _usd),
        ),
      ],
      currency: _usd,
    )!;

    expect(request.start, LocalDate(2026, 9, 30));
    expect(request.end, LocalDate(2026, 10, 13));
    expect(request.openingValue, Money.fromMinor(100000, _usd));
    expect(request.closingValue, Money.fromMinor(150000, _usd));
    expect(request.flows, hasLength(1));

    final result = calculateReturns(request);
    // 150000 / (100000 + 50000) - 1 = 0.
    expect(result.cumulativeTwr.percent!.value, Decimal.zero);
  });

  test('all opens at the first recorded value', () {
    final request = returnsRequestFor(
      period: ReturnsPeriod.all,
      points: _points(),
      flows: const <ReturnFlow>[],
      currency: _usd,
    )!;

    expect(request.start, LocalDate(2025, 10, 31));
    expect(request.openingValue, Money.fromMinor(110000, _usd));
  });

  test('a period with no point far enough back takes the oldest', () {
    final request = returnsRequestFor(
      period: ReturnsPeriod.fiveYears,
      points: _points(),
      flows: const <ReturnFlow>[],
      currency: _usd,
    )!;

    expect(request.start, LocalDate(2025, 10, 31));
  });

  test('a missing opening value has no request', () {
    final request = returnsRequestFor(
      period: ReturnsPeriod.oneMonth,
      points: <PortfolioHistoryPoint>[
        _point(LocalDate(2026, 9, 30), null),
        _point(LocalDate(2026, 10, 13), 150000),
      ],
      flows: const <ReturnFlow>[],
      currency: _usd,
    );

    expect(request, isNull);
  });

  test('the map holds one request a period, and skips a Missing one', () {
    final requests = returnsRequestsFor(
      points: <PortfolioHistoryPoint>[
        _point(LocalDate(2026, 9, 30), null),
        _point(LocalDate(2026, 10, 13), 150000),
      ],
      flows: const <ReturnFlow>[],
      currency: _usd,
    );
    expect(requests, isEmpty);

    final full = returnsRequestsFor(
      points: _points(),
      flows: const <ReturnFlow>[],
      currency: _usd,
    );
    expect(full.keys, containsAll(ReturnsPeriod.values));
  });
}
