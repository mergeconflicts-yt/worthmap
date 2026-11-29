// X46 (SCREENS; SPEC 6.6, 9.2; flow F10): What you owe.
//
// The read holds the liability balances, the loan and card facts, and the
// monthly debt payments. It writes nothing. The feature formats no money.
library;

import 'package:decimal/decimal.dart';

import '../../core/dates.dart';
import '../../core/percent.dart';

/// X46: one loan and its repayment facts.
final class LoanOwe {
  const LoanOwe({
    required this.id,
    required this.name,
    required this.leftMinor,
    required this.borrowedMinor,
    required this.emiMinor,
    required this.emiDay,
    required this.rateText,
    required this.rateType,
    this.institution,
    this.endDate,
    this.payingAccountName,
    this.payingAccountId,
    this.prepayment,
  });

  final String id;
  final String name;
  final String? institution;

  /// What is left to pay. Null is Missing (never zero).
  final int? leftMinor;

  /// The amount borrowed.
  final int borrowedMinor;
  final int emiMinor;
  final int emiDay;

  /// The rate as a fraction (0.07 is 7%).
  final String rateText;

  /// `fixed` or `floating`.
  final String rateType;
  final LocalDate? endDate;
  final String? payingAccountName;
  final String? payingAccountId;

  /// The prepayment rule the user entered, or null when none is recorded.
  final String? prepayment;

  /// The part of the loan already repaid. Null when the left amount is
  /// Missing.
  int? get paidOffMinor {
    final left = leftMinor;
    return left == null ? null : borrowedMinor - left;
  }

  /// SPEC 4.1: the paid-off share, or null when it cannot be known.
  Percent? get paidOffShare => borrowedMinor <= 0 || paidOffMinor == null
      ? null
      : Percent.fromFraction(
          paidOffMinor! <= 0
              ? Decimal.zero
              : (Decimal.fromInt(paidOffMinor!) /
                      Decimal.fromInt(borrowedMinor))
                  .toDecimal(scaleOnInfinitePrecision: 6),
        );
}

/// X46: one card and its statement facts.
final class CardOwe {
  const CardOwe({
    required this.id,
    required this.name,
    required this.balanceMinor,
    this.institution,
    this.limitMinor,
    this.fullAmountMinor,
    this.minimumMinor,
    this.dueDate,
    this.statementCloseDate,
    this.newSpendingMinor,
    this.feesYearMinor,
    this.annualFeeMinor,
    this.annualFeeDate,
    this.payingAccountName,
    this.payingAccountId,
    this.payingAccountAfterMinor,
  });

  final String id;
  final String name;
  final String? institution;

  /// The owed balance today. Null is Missing (never zero).
  final int? balanceMinor;

  /// The statement facts; null is Missing until a statement exists.
  final int? fullAmountMinor;
  final int? minimumMinor;
  final LocalDate? dueDate;

  final int? limitMinor;

  /// The close date of the newest statement.
  final LocalDate? statementCloseDate;

  /// X48: the charges since the statement closed.
  final int? newSpendingMinor;

  /// X48: the fees recorded on this card this year.
  final int? feesYearMinor;
  final int? annualFeeMinor;
  final LocalDate? annualFeeDate;
  final String? payingAccountName;
  final String? payingAccountId;

  /// The paying account's balance after this statement is paid.
  final int? payingAccountAfterMinor;

  /// SPEC 4.1: the used share of the limit, or null when it cannot be known.
  Percent? get limitUsedShare {
    final limit = limitMinor;
    if (limit == null || limit <= 0) {
      return null;
    }
    final used = fullAmountMinor ?? balanceMinor;
    if (used == null) {
      return null;
    }
    final fraction = (Decimal.fromInt(used) / Decimal.fromInt(limit))
        .toDecimal(scaleOnInfinitePrecision: 6);
    return Percent.fromFraction(fraction);
  }

  /// The limit left after the statement amount.
  int? get limitLeftMinor {
    final limit = limitMinor;
    if (limit == null) {
      return null;
    }
    final used = fullAmountMinor ?? balanceMinor;
    return used == null ? null : limit - used;
  }
}

/// X48: one card with its statement, spending and recent payments.
final class CardDetailView {
  const CardDetailView({
    required this.card,
    required this.recent,
    required this.today,
  });

  final CardOwe card;
  final List<CardRecentPayment> recent;
  final LocalDate today;
}

/// One recent payment on the card (X48 "Recent").
final class CardRecentPayment {
  const CardRecentPayment({
    required this.id,
    required this.date,
    required this.amountMinor,
    required this.currencyCode,
    this.merchantName,
    this.categoryName,
  });

  final String id;
  final LocalDate date;
  final int amountMinor;
  final String currencyCode;
  final String? merchantName;
  final String? categoryName;
}

/// X46: every liability and the debt facts.
final class OweView {
  const OweView({
    required this.currencyCode,
    required this.today,
    required this.loans,
    required this.cards,
    required this.totalMinor,
    this.otherCount = 0,
    this.otherNames = const <String>[],
    this.paymentsPerMonthMinor,
    this.moneyInMonthMinor,
    this.feesYearMinor,
  });

  final String currencyCode;
  final LocalDate today;

  /// By name. Never empty when a liability exists.
  final List<LoanOwe> loans;
  final List<CardOwe> cards;

  /// The sum of the liability balances. Null when any is Missing.
  final int? totalMinor;

  /// Liabilities with no detail family yet (money borrowed, tax due).
  final int otherCount;
  final List<String> otherNames;

  /// Loan EMIs plus the card statement amounts a month. Null when a card
  /// amount cannot be known.
  final int? paymentsPerMonthMinor;

  /// SPEC 4.4: money in for the month, or null when it is not known.
  final int? moneyInMonthMinor;

  /// The fees recorded this year (SPEC 4.10). The loan interest comes with
  /// the P4-06 schedule.
  final int? feesYearMinor;

  int get itemCount => loans.length + cards.length + otherCount;

  /// The split bar parts, loans first, then cards, then other.
  List<int> get splitParts => <int>[
        for (final loan in loans) loan.leftMinor ?? 0,
        for (final card in cards) card.balanceMinor ?? 0,
      ];

  /// SPEC 4.1: the shares of the split bar, largest remainder, in bar order.
  List<Percent> get splitShares => Percent.split(
        <Decimal>[
          for (final part in splitParts) Decimal.fromInt(part),
        ],
      );
}

/// The X46 data port.
abstract interface class OweGateway {
  Future<OweView> load();

  /// X47: one loan, or null when it is absent.
  Future<LoanOwe?> loadLoan(String id);

  /// X48: one card with its statement and recent payments, or null.
  Future<CardDetailView?> loadCard(String id);
}

/// The app composition has not mounted a gateway.
final class UnavailableOweGateway implements OweGateway {
  const UnavailableOweGateway();

  @override
  Future<OweView> load() async => throw const OweError(OweErrorCode.notWired);

  @override
  Future<LoanOwe?> loadLoan(String id) async =>
      throw const OweError(OweErrorCode.notWired);

  @override
  Future<CardDetailView?> loadCard(String id) async =>
      throw const OweError(OweErrorCode.notWired);
}

/// Typed, safe failure codes (no amount or name in the text).
enum OweErrorCode { notWired, loadFailed }

class OweError implements Exception {
  const OweError(this.code);

  final OweErrorCode code;

  @override
  String toString() => 'OweError(${code.name})';
}
