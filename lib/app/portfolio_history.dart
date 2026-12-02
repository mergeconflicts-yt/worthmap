// SPEC 4.5, 6.7; SCREENS X43; DECISIONS `X43-PERIOD-HISTORY`: the prepared
// portfolio history.
//
// The domain in `lib/domain/investments/value_history.dart` answers "what was
// this worth on that date" from recorded facts. This file supplies the facts:
// each holding's authored transactions, its local quotes and its dated rate
// rows, plus the account cash on the date.
//
// A quote or a rate older than the date marks the point estimated, never
// Missing: the number is exact for the price the app last recorded (SPEC 4.9).
library;

import 'package:decimal/decimal.dart';

import '../core/dates.dart';
import '../core/money.dart';
import '../data/repositories/portfolio.dart';
import '../data/repositories/prices.dart';
import '../domain/investments/position.dart';
import '../domain/investments/value_history.dart';
import '../domain/prices/exchange_rate.dart';

/// One holding and the dated rows that value it.
final class PortfolioHistoryInput {
  const PortfolioHistoryInput({required this.holding, required this.quotes});

  final PortfolioHoldingRead holding;

  /// The local quotes of the security, oldest first.
  final List<ManualQuoteRow> quotes;
}

/// The value on each [dates] entry, oldest first.
///
/// [cashAt] returns the cash in the investment accounts on a date, or null
/// when a balance is Missing. A date with no quote before it is Missing.
List<PortfolioHistoryPoint> preparePortfolioHistory({
  required List<PortfolioHistoryInput> inputs,
  required Currency mainCurrency,
  required List<LocalDate> dates,
  required Money? Function(LocalDate date) cashAt,
  LocalDate? today,
}) {
  final histories = <HoldingHistory>[
    for (final input in inputs)
      HoldingHistory(
        holdingId: input.holding.holdingId,
        securityId: input.holding.security.id,
        currency: Currency.of(input.holding.security.currency),
        transactions: <InvestmentTransaction>[
          for (final transaction in input.holding.transactions)
            if (_type(transaction.type) case final type?)
              InvestmentTransaction(
                id: transaction.id,
                type: type,
                date: LocalDate.parse(transaction.date),
                accountId: input.holding.accountId,
                securityId: input.holding.security.id,
                quantity: _decimal(transaction.quantityDecimal),
                currency: Currency.of(input.holding.security.currency),
                price: transaction.priceDecimal == null
                    ? null
                    : Decimal.tryParse(transaction.priceDecimal!),
                amount: transaction.amountMinor == null
                    ? null
                    : Money.fromMinor(
                        transaction.amountMinor!,
                        Currency.of(input.holding.security.currency),
                      ),
                fees: transaction.feeMinor == null
                    ? null
                    : Money.fromMinor(
                        transaction.feeMinor!,
                        Currency.of(input.holding.security.currency),
                      ),
                tax: transaction.taxMinor == null
                    ? null
                    : Money.fromMinor(
                        transaction.taxMinor!,
                        Currency.of(input.holding.security.currency),
                      ),
              ),
        ],
        priceAt: (LocalDate date) => _priceOn(input.quotes, date),
        rateAt: (LocalDate date) => _rateOn(
          input.holding.fxHistory,
          Currency.of(input.holding.security.currency),
          date,
        ),
      ),
  ];

  return buildValueHistory(
    holdings: histories,
    mainCurrency: mainCurrency,
    dates: dates,
    cashAt: cashAt,
    estimatedAt: (LocalDate date) => inputs.any(
      (PortfolioHistoryInput input) =>
          _isOlderThan(_quoteDateOn(input.quotes, date), date),
    ),
  );
}

/// The last price on or before [date], or null when none is recorded.
Decimal? _priceOn(List<ManualQuoteRow> quotes, LocalDate date) {
  ManualQuoteRow? best;
  for (final quote in quotes) {
    if (quote.date.compareTo(date.toString()) > 0) {
      continue;
    }
    if (best == null || quote.date.compareTo(best.date) >= 0) {
      best = quote;
    }
  }
  return best == null ? null : Decimal.tryParse(best.priceDecimal);
}

LocalDate? _quoteDateOn(List<ManualQuoteRow> quotes, LocalDate date) {
  ManualQuoteRow? best;
  for (final quote in quotes) {
    if (quote.date.compareTo(date.toString()) > 0) {
      continue;
    }
    if (best == null || quote.date.compareTo(best.date) >= 0) {
      best = quote;
    }
  }
  return best == null ? null : LocalDate.tryParse(best.date);
}

/// The dated pair on or before [date], in either direction.
ExchangeRate? _rateOn(
  List<FxRateRow> history,
  Currency currency,
  LocalDate date,
) {
  FxRateRow? best;
  for (final row in history) {
    if (row.date.compareTo(date.toString()) > 0) {
      continue;
    }
    if (best == null || row.date.compareTo(best.date) >= 0) {
      best = row;
    }
  }
  if (best == null) {
    return null;
  }
  return ExchangeRate(
    base: Currency.of(best.baseCurrency),
    quote: Currency.of(best.quoteCurrency),
    rate: Decimal.parse(best.rateDecimal),
  );
}

/// A quote older than the point is an estimate, never Missing.
bool _isOlderThan(LocalDate? quoteDate, LocalDate date) =>
    quoteDate != null && quoteDate.compareTo(date) < 0;

Decimal _decimal(String text) {
  if (text.trim().isEmpty) {
    return Decimal.zero;
  }
  return Decimal.tryParse(text) ?? Decimal.zero;
}

InvestmentTransactionType? _type(String name) {
  for (final type in InvestmentTransactionType.values) {
    if (type.name == name) {
      return type;
    }
  }
  return null;
}
