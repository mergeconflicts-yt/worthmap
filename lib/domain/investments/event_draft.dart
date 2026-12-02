// C04 (SPEC 4.5, 9.4; DECISIONS `C04-SCOPE`): one recorded investment event.
//
// The form saves a buy, a sell or a dividend. The rules live here, so the form
// and the write read one answer: a sell above the shares held on its date
// writes nothing, a price is required for a share event, and a fee, tax or
// dividend figure is never negative.
//
// Nothing here guesses a same-day order (G03). A buy and a sell on one date
// keep an unknown order, and the sale's cost stays Missing downstream.

import 'package:decimal/decimal.dart';

import '../../core/dates.dart';
import '../../core/money.dart';

/// The three event types C04 writes in v1 (DECISIONS `C04-SCOPE`).
enum InvestmentEventType {
  buy('buy'),
  sell('sell'),
  dividend('dividend');

  const InvestmentEventType(this.databaseValue);

  /// The stored `investment_transactions.type` value (SPEC 9.4).
  final String databaseValue;

  /// True for an event that moves shares.
  bool get isShareEvent => this != InvestmentEventType.dividend;
}

/// The first rule a draft breaks. One answer, so the form shows one message.
enum InvestmentEventProblem {
  missingAccount,
  missingSecurity,
  futureDate,
  quantityNotPositive,
  priceNotPositive,
  amountNotPositive,
  negativeFee,
  negativeTax,
  feesAboveProceeds,
  taxAboveAmount,
  sellAboveHeld,
}

/// One C04 draft, before it is written.
final class InvestmentEventDraft {
  InvestmentEventDraft({
    required this.type,
    required this.accountId,
    required this.securityId,
    required this.currency,
    required this.date,
    required this.quantity,
    this.price,
    this.amount,
    this.fee,
    this.tax,
  });

  final InvestmentEventType type;
  final String accountId;
  final String securityId;
  final Currency currency;
  final LocalDate date;

  /// The share quantity. Zero for a dividend.
  final Decimal quantity;

  /// The price per share. Required for a buy or a sell.
  final Decimal? price;

  /// The dividend amount, before withholding tax. Null for a share event.
  final Money? amount;

  /// Fees paid on the event. Null reads as zero.
  final Money? fee;

  /// Tax withheld on the event. Null reads as zero.
  final Money? tax;
}

/// The outcome of the checks: one problem or none, with the shares held.
final class InvestmentEventCheck {
  const InvestmentEventCheck({
    required this.problem,
    required this.heldOnDate,
  });

  /// Null when the draft can be written.
  final InvestmentEventProblem? problem;

  /// The shares held on the draft date, from the caller's position book.
  final Decimal heldOnDate;

  bool get isValid => problem == null;
}

/// Checks one draft against SPEC 4.5 and 9.4 and the decision `C04-SCOPE`.
///
/// [heldOnDate] is the quantity held on [InvestmentEventDraft.date] before this
/// event; the caller reads it from its position book. The check runs in a fixed
/// order, so one draft always reports the same problem.
InvestmentEventCheck checkInvestmentEvent({
  required InvestmentEventDraft draft,
  required LocalDate today,
  required Decimal heldOnDate,
}) {
  InvestmentEventProblem? problem;

  if (draft.accountId.trim().isEmpty) {
    problem = InvestmentEventProblem.missingAccount;
  } else if (draft.securityId.trim().isEmpty) {
    problem = InvestmentEventProblem.missingSecurity;
  } else if (draft.date.compareTo(today) > 0) {
    problem = InvestmentEventProblem.futureDate;
  } else if (draft.fee != null && draft.fee!.minor < 0) {
    problem = InvestmentEventProblem.negativeFee;
  } else if (draft.tax != null && draft.tax!.minor < 0) {
    problem = InvestmentEventProblem.negativeTax;
  } else if (draft.type == InvestmentEventType.dividend) {
    final amount = draft.amount;
    if (amount == null || amount.minor <= 0) {
      problem = InvestmentEventProblem.amountNotPositive;
    } else if ((draft.tax?.minor ?? 0) > amount.minor) {
      problem = InvestmentEventProblem.taxAboveAmount;
    }
  } else {
    if (draft.quantity <= Decimal.zero) {
      problem = InvestmentEventProblem.quantityNotPositive;
    } else if (draft.price == null || draft.price! <= Decimal.zero) {
      problem = InvestmentEventProblem.priceNotPositive;
    } else if (draft.type == InvestmentEventType.sell) {
      if (draft.quantity > heldOnDate) {
        problem = InvestmentEventProblem.sellAboveHeld;
      } else if ((draft.fee?.minor ?? 0) + (draft.tax?.minor ?? 0) >
          draft.grossProceeds.minor) {
        problem = InvestmentEventProblem.feesAboveProceeds;
      }
    }
  }

  return InvestmentEventCheck(problem: problem, heldOnDate: heldOnDate);
}

extension InvestmentEventAmounts on InvestmentEventDraft {
  /// The gross value of a share event: quantity × price, one half-even round
  /// to the currency's minor units (SPEC 4.1, 4.5).
  Money get grossProceeds {
    final price = this.price;
    if (price == null || !type.isShareEvent) {
      return Money.zero(currency);
    }
    return Money.fromDecimal(quantity * price, currency);
  }

  /// The cash that leaves the account for a buy: gross + fee + tax. Buy fees
  /// and taxes stay in the cost basis (SPEC 4.5).
  Money get buyCashOut =>
      grossProceeds +
      (fee ?? Money.zero(currency)) +
      (tax ?? Money.zero(currency));

  /// The cash that arrives for a sell: gross − fee − tax (SPEC 4.5). The
  /// check refuses a sale whose fees and tax exceed the gross.
  Money get sellCashIn =>
      grossProceeds -
      (fee ?? Money.zero(currency)) -
      (tax ?? Money.zero(currency));

  /// The cash that arrives for a dividend: amount − withholding tax
  /// (SPEC 4.5).
  Money get dividendCashIn =>
      (amount ?? Money.zero(currency)) - (tax ?? Money.zero(currency));

  /// The cash effect of the event, positive into the account.
  Money get cashEffect => switch (type) {
        InvestmentEventType.buy => -buyCashOut,
        InvestmentEventType.sell => sellCashIn,
        InvestmentEventType.dividend => dividendCashIn,
      };
}
