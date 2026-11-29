// SPEC 13.12; SYSTEM_DESIGN 7: the XIRR solver limits and ambiguity rules.

import 'package:contour/core/dates.dart';
import 'package:contour/domain/returns/xirr.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a non-positive day base is a programmer error', () {
    expect(
      () => solveXirr(
        start: LocalDate(2025, 1, 1),
        dayBase: 0,
        flows: const <XirrFlow>[],
      ),
      throwsArgumentError,
    );
  });

  test('a flow before the start is a programmer error', () {
    expect(
      () => solveXirr(
        start: LocalDate(2025, 1, 1),
        dayBase: 365,
        flows: <XirrFlow>[
          XirrFlow(
            date: LocalDate(2024, 12, 31),
            amount: BigInt.from(1),
          ),
        ],
      ),
      throwsArgumentError,
    );
  });

  test('flows of one sign have no root', () {
    final outcome = solveXirr(
      start: LocalDate(2025, 1, 1),
      dayBase: 365,
      flows: <XirrFlow>[
        XirrFlow(date: LocalDate(2025, 1, 1), amount: BigInt.from(-100)),
        XirrFlow(date: LocalDate(2026, 1, 1), amount: BigInt.from(-10)),
      ],
    );
    expect(outcome.status, XirrStatus.noRoot);
    expect(outcome.rate, isNull);
  });

  test('a multiple-sign-change history with one root is solved', () {
    // -100, +50, -10, +10 gives one positive root near -39.32% a year.
    final outcome = solveXirr(
      start: LocalDate(2025, 1, 1),
      dayBase: 365,
      flows: <XirrFlow>[
        XirrFlow(date: LocalDate(2025, 1, 1), amount: BigInt.from(-10000)),
        XirrFlow(date: LocalDate(2026, 1, 1), amount: BigInt.from(5000)),
        XirrFlow(date: LocalDate(2027, 1, 1), amount: BigInt.from(-1000)),
        XirrFlow(date: LocalDate(2028, 1, 1), amount: BigInt.from(1000)),
      ],
    );
    expect(outcome.status, XirrStatus.solved);
    final rate = outcome.rate!;
    expect(
      (rate - Decimal.parse('-0.3932074044')).abs() <= Decimal.parse('0.0001'),
      isTrue,
    );
  });

  test('a double root is one rate', () {
    // -100, +220, -121 touches zero at exactly 10% a year.
    final outcome = solveXirr(
      start: LocalDate(2025, 1, 1),
      dayBase: 365,
      flows: <XirrFlow>[
        XirrFlow(date: LocalDate(2025, 1, 1), amount: BigInt.from(-10000)),
        XirrFlow(date: LocalDate(2026, 1, 1), amount: BigInt.from(22000)),
        XirrFlow(date: LocalDate(2027, 1, 1), amount: BigInt.from(-12100)),
      ],
    );
    expect(outcome.status, XirrStatus.solved);
    expect(outcome.rate, Decimal.parse('0.1'));
  });
}
