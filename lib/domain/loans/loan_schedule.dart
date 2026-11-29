// SPEC 13.7, 13.16: the monthly loan schedule.
//
// One EMI a month on the recorded day, clamped to the month end. Interest is
// the balance times the monthly rate, rounded once to the minor unit;
// principal is the EMI less the interest. The last EMI is the one that clears
// the rest, so 22 payments repay the Appendix A loan exactly and no rounding
// drift stays behind.
//
// Money is integer minor units and the rate is Decimal; no `double`
// (AGENTS 2.3). The schedule is pure: the caller passes today and the loan
// facts.
library;

import 'package:decimal/decimal.dart';

import '../../core/dates.dart';
import '../../core/decimal.dart';
import '../../core/money.dart';
import '../periods/period_math.dart';

/// The cap on generated payments (100 years). An EMI that does not cover the
/// monthly interest never clears; the schedule stops here.
const int kMaxLoanPayments = 1200;

/// One EMI of the schedule.
final class LoanScheduleEntry {
  const LoanScheduleEntry({
    required this.date,
    required this.emi,
    required this.principal,
    required this.interest,
    required this.left,
    required this.finalPayment,
  });

  final LocalDate date;

  /// The amount paid. The final EMI is the rest of the loan plus its interest.
  final Money emi;
  final Money principal;
  final Money interest;

  /// The balance after this EMI.
  final Money left;

  /// True for the EMI that clears the balance.
  final bool finalPayment;
}

/// The whole plan for one loan.
final class LoanSchedule {
  const LoanSchedule({required this.entries, required this.clears});

  final List<LoanScheduleEntry> entries;

  /// False when the EMI never repays the loan (the interest is not covered).
  final bool clears;
}

/// SPEC 13.7: the exact monthly schedule from [balance] on [from].
///
/// [emiDay] is 1 to 31; a month without that day uses its last day. A payment
/// on [from] itself comes first. A zero balance has no payments.
LoanSchedule buildLoanSchedule({
  required Money balance,
  required LocalDate from,
  required int emiDay,
  required Money emi,
  required Decimal annualRate,
}) {
  if (emiDay < 1 || emiDay > 31) {
    throw ArgumentError.value(emiDay, 'emiDay', 'Must be 1 to 31');
  }
  if (emi.isNegative) {
    throw ArgumentError.value(emi.minor, 'emi', 'Not negative');
  }
  if (annualRate < Decimal.zero) {
    throw ArgumentError.value(annualRate, 'annualRate', 'Not negative');
  }
  if (balance.currency != emi.currency) {
    throw ArgumentError.value(
      emi.currency.code,
      'emi',
      'Must use the loan currency',
    );
  }
  if (balance.minor <= 0) {
    return const LoanSchedule(entries: <LoanScheduleEntry>[], clears: true);
  }

  final monthlyRate = (annualRate / Decimal.fromInt(12)).toDecimal(
    scaleOnInfinitePrecision: 12,
  );
  final entries = <LoanScheduleEntry>[];
  var remaining = balance;
  var date = _firstDate(from, emiDay);
  while (remaining.minor > 0 && entries.length < kMaxLoanPayments) {
    final interest = _round(
      Decimal.fromInt(remaining.minor) * monthlyRate,
      balance.currency,
    );
    var principal = emi - interest;
    if (principal.minor <= 0) {
      return LoanSchedule(
        entries: List<LoanScheduleEntry>.unmodifiable(entries),
        clears: false,
      );
    }
    var paid = emi;
    var finalPayment = false;
    if (principal.minor >= remaining.minor) {
      principal = remaining;
      paid = principal + interest;
      finalPayment = true;
    }
    remaining = remaining - principal;
    entries.add(
      LoanScheduleEntry(
        date: date,
        emi: paid,
        principal: principal,
        interest: interest,
        left: remaining,
        finalPayment: finalPayment,
      ),
    );
    date = _nextDate(date, emiDay);
  }

  return LoanSchedule(
    entries: List<LoanScheduleEntry>.unmodifiable(entries),
    clears: remaining.minor == 0,
  );
}

/// The first payment date: this month's [emiDay] when it is not before [from],
/// else next month's.
LocalDate _firstDate(LocalDate from, int emiDay) {
  final thisMonth = _dayIn(from.year, from.month, emiDay);
  if (thisMonth.compareTo(from) >= 0) {
    return thisMonth;
  }
  final next = addMonths(LocalDate(from.year, from.month, 1), 1);
  return _dayIn(next.year, next.month, emiDay);
}

LocalDate _nextDate(LocalDate date, int emiDay) {
  final next = addMonths(LocalDate(date.year, date.month, 1), 1);
  return _dayIn(next.year, next.month, emiDay);
}

/// [day] clamped to the last day of the month.
LocalDate _dayIn(int year, int month, int day) {
  final last = DateTime.utc(year, month + 1, 0).day;
  return LocalDate(year, month, day > last ? last : day);
}

Money _round(Decimal minorAmount, Currency currency) {
  final rounded = roundToScale(minorAmount, 0, RoundingMode.halfEven);
  return Money.fromMinor(rounded.toBigInt().toInt(), currency);
}
