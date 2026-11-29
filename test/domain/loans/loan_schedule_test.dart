// SPEC 13.7, 13.16; SCREENS X47: the exact monthly loan schedule.
//
// Appendix A: $8,400 left at 7% fixed, EMI $420 on the 30th. The X47 sample
// rows are whole dollars (30 Oct 371 / 49 / 8,029; 30 Nov 373 / 47 / 7,656;
// 30 Dec 375 / 45 / 7,281; 30 Jan 2027 378 / 42 / 6,903). The schedule rounds
// the interest to the minor unit, so later rows carry cents; the first row is
// exact and every row rounds to the sample dollar. DECISIONS
// `X47-SCHEDULE-ROUNDING`.
// The final EMI clears the balance: no rounding drift.

import 'package:contour/core/dates.dart';
import 'package:contour/core/money.dart';
import 'package:contour/domain/loans/loan_schedule.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

const Currency usd = Currency.usd;

Money dollars(int whole) => Money.fromMinor(whole * 100, usd);

LoanSchedule carLoan() => buildLoanSchedule(
      balance: dollars(8400),
      from: LocalDate(2026, 10, 13),
      emiDay: 30,
      emi: dollars(420),
      annualRate: Decimal.parse('0.07'),
    );

void main() {
  test('the first four rows match the X47 sample', () {
    final schedule = carLoan();
    final rows = schedule.entries.take(4).toList();

    expect(
      <String>[for (final row in rows) row.date.toString()],
      <String>['2026-10-30', '2026-11-30', '2026-12-30', '2027-01-30'],
    );
    expect(<int>[
      for (final row in rows) row.principal.minor,
    ], <int>[
      37100,
      37316,
      37534,
      37753,
    ]);
    expect(<int>[
      for (final row in rows) row.interest.minor,
    ], <int>[
      4900,
      4684,
      4466,
      4247,
    ]);
    expect(<int>[
      for (final row in rows) row.left.minor,
    ], <int>[
      802900,
      765584,
      728050,
      690297,
    ]);
    // The sample dollars: 371/49/8,029; 373/47/7,656; 375/45/7,281; 378/42/6,903.
    expect(<int>[
      for (final row in rows) (row.principal.minor / 100).round(),
    ], <int>[
      371,
      373,
      375,
      378,
    ]);
    expect(<int>[
      for (final row in rows) (row.interest.minor / 100).round(),
    ], <int>[
      49,
      47,
      45,
      42,
    ]);
  });

  test('the plan clears the balance in 22 EMIs', () {
    final schedule = carLoan();
    expect(schedule.clears, isTrue);
    expect(schedule.entries, hasLength(22));
    expect(schedule.entries.last.left, dollars(0));
    expect(schedule.entries.last.date, LocalDate(2028, 7, 30));
    expect(schedule.entries.last.finalPayment, isTrue);
    expect(
      schedule.entries.last.emi.minor,
      lessThanOrEqualTo(dollars(420).minor),
    );
  });

  test('every principal is paid down and the parts add up', () {
    final schedule = carLoan();
    var principal = Money.fromMinor(0, usd);
    var interest = Money.fromMinor(0, usd);
    for (final row in schedule.entries) {
      expect(row.principal.minor, greaterThan(0));
      expect(row.interest.minor, greaterThanOrEqualTo(0));
      expect(row.emi, row.principal + row.interest);
      expect(row.left.minor, greaterThanOrEqualTo(0));
      principal = principal + row.principal;
      interest = interest + row.interest;
    }
    expect(principal, dollars(8400));
    expect(interest.minor, greaterThan(0));
  });

  test('the last EMI is the one that clears the rest', () {
    final schedule = carLoan();
    final last = schedule.entries.last;
    final previous = schedule.entries[schedule.entries.length - 2];
    expect(last.principal, previous.left);
    expect(last.emi.minor, lessThanOrEqualTo(42000));
  });

  test('a zero rate pays equal parts and no interest', () {
    final schedule = buildLoanSchedule(
      balance: dollars(840),
      from: LocalDate(2026, 10, 1),
      emiDay: 30,
      emi: dollars(42),
      annualRate: Decimal.zero,
    );
    expect(schedule.entries, hasLength(20));
    expect(schedule.entries.first.principal, dollars(42));
    expect(schedule.entries.first.interest, dollars(0));
    expect(schedule.entries.last.left, dollars(0));
  });

  test('the EMI day clamps to the month end', () {
    final schedule = buildLoanSchedule(
      balance: dollars(1000),
      from: LocalDate(2027, 1, 15),
      emiDay: 31,
      emi: dollars(500),
      annualRate: Decimal.zero,
    );
    expect(schedule.entries.first.date, LocalDate(2027, 1, 31));
    expect(schedule.entries[1].date, LocalDate(2027, 2, 28));
  });

  test('a payment on the EMI day itself comes first', () {
    final schedule = buildLoanSchedule(
      balance: dollars(1000),
      from: LocalDate(2026, 10, 30),
      emiDay: 30,
      emi: dollars(500),
      annualRate: Decimal.zero,
    );
    expect(schedule.entries.first.date, LocalDate(2026, 10, 30));
  });

  test('an EMI below the monthly interest writes no payment', () {
    final schedule = buildLoanSchedule(
      balance: dollars(8400),
      from: LocalDate(2026, 10, 13),
      emiDay: 30,
      emi: dollars(10),
      annualRate: Decimal.parse('0.07'),
    );
    expect(schedule.clears, isFalse);
    expect(schedule.entries, isEmpty);
  });

  test('a tiny EMI stops at the payment cap', () {
    final schedule = buildLoanSchedule(
      balance: dollars(2000000),
      from: LocalDate(2026, 10, 13),
      emiDay: 30,
      emi: dollars(11675),
      annualRate: Decimal.parse('0.07'),
    );
    expect(schedule.clears, isFalse);
    expect(schedule.entries, hasLength(kMaxLoanPayments));
    expect(schedule.entries.last.left.minor, greaterThan(0));
  });

  test('a zero balance has no payments', () {
    final schedule = buildLoanSchedule(
      balance: dollars(0),
      from: LocalDate(2026, 10, 13),
      emiDay: 30,
      emi: dollars(420),
      annualRate: Decimal.parse('0.07'),
    );
    expect(schedule.entries, isEmpty);
    expect(schedule.clears, isTrue);
  });

  test('a negative EMI is a programmer error', () {
    expect(
      () => buildLoanSchedule(
        balance: dollars(100),
        from: LocalDate(2026, 10, 13),
        emiDay: 30,
        emi: dollars(-1),
        annualRate: Decimal.zero,
      ),
      throwsArgumentError,
    );
  });
}
