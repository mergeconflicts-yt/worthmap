// SPEC 4.5; SCREENS X43h: the currency effect of one holding.
//
// The effect is the part of the gain that comes from exchange-rate changes:
// the holding's local value converted at today's rate, less the same local
// value converted at the purchase-date rate. The purchase date is the first
// acquisition of the shares held now (DECISIONS `X43H-CURRENCY-EFFECT`). A
// missing rate makes the effect Missing, never zero (SPEC 4.3).

import 'package:decimal/decimal.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../prices/exchange_rate.dart';
import 'position.dart';

/// The currency effect of one holding, in the main currency.
final class CurrencyEffect {
  const CurrencyEffect({required this.amount, required this.currency});

  /// The effect, or null when a rate is Missing.
  final Money? amount;

  /// The security currency code.
  final String currency;
}

/// SPEC 4.5: the currency effect of one holding.
///
/// A holding in the main currency has a zero effect. Otherwise the effect is
/// [quantity] × [price] in [securityCurrency], converted at today's rate less
/// the same value at the first acquisition's rate.
CurrencyEffect currencyEffectOf({
  required List<InvestmentTransaction> transactions,
  required Decimal? quantity,
  required Decimal? price,
  required Currency securityCurrency,
  required Currency mainCurrency,
  required ExchangeRate? Function(Currency currency, LocalDate date) rateOn,
  required ExchangeRate? rateToday,
}) {
  if (securityCurrency == mainCurrency) {
    return CurrencyEffect(
      amount: Money.zero(mainCurrency),
      currency: securityCurrency.code,
    );
  }
  final effectMissing = CurrencyEffect(
    amount: null,
    currency: securityCurrency.code,
  );
  if (quantity == null || price == null || quantity <= Decimal.zero) {
    return effectMissing;
  }
  LocalDate? first;
  for (final transaction in transactions) {
    final acquisition = switch (transaction.type) {
      InvestmentTransactionType.buy ||
      InvestmentTransactionType.vest ||
      InvestmentTransactionType.esppPurchase ||
      InvestmentTransactionType.transferIn =>
        true,
      _ => false,
    };
    if (!acquisition) {
      continue;
    }
    if (first == null || transaction.date.compareTo(first) < 0) {
      first = transaction.date;
    }
  }
  if (first == null) {
    return effectMissing;
  }
  final startRate = rateOn(securityCurrency, first);
  if (startRate == null || rateToday == null) {
    return effectMissing;
  }
  final localValue = Money.fromDecimal(quantity * price, securityCurrency);
  final today = rateToday.convert(localValue, mainCurrency);
  final start = startRate.convert(localValue, mainCurrency);
  if (today == null || start == null) {
    return effectMissing;
  }
  return CurrencyEffect(
    amount: today - start,
    currency: securityCurrency.code,
  );
}
