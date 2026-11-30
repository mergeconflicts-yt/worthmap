// X43 (SPEC 4.5, 6.7; SCREENS X43; flow F11): the read behind the investments
// hub.
//
// The gateway values each holding at the newest local quote and FX pair, adds
// the cash in each investment account once, and prepares the hero, the
// holdings list, the currency split and the facts. A missing price, rate or
// account balance makes its number Missing, never zero (SPEC 4.9).
//
// Invested, Unrealised and Realised stay Missing here: the cost basis in the
// main currency, the sale ledger and the returns engine are later P4 tasks
// (P4-16, P4-17). Each metric is available or Missing on its own.
//
// The read is one holding at a time for now (DECISIONS `P4-PORTFOLIO-VALUE`);
// a bounded batch read belongs to the X43 performance work.
library;

import 'package:decimal/decimal.dart';

import '../core/dates.dart';
import '../core/money.dart';
import '../core/percent.dart';
import '../data/repositories/accounts.dart';
import '../data/repositories/occurrences.dart';
import '../data/repositories/portfolio.dart';
import '../data/repositories/prices.dart';
import '../data/repositories/schedules.dart';
import '../domain/investments/invested.dart';
import '../domain/investments/position.dart';
import '../domain/investments/valuation.dart';
import '../domain/periods/period_math.dart';
import '../domain/periods/period_range.dart';
import '../domain/prices/exchange_rate.dart';
import '../features/investments/portfolio_models.dart';

/// X43: the prepared investments hub, or null when it is unavailable.
abstract interface class PortfolioGateway {
  Future<PortfolioView?> load();
}

/// The release default until the vault composition supplies the read.
final class UnavailablePortfolioGateway implements PortfolioGateway {
  const UnavailablePortfolioGateway();

  @override
  Future<PortfolioView?> load() async => null;
}

/// One investment account and its balance at the value date.
final class PortfolioAccountRead {
  const PortfolioAccountRead({
    required this.id,
    required this.name,
    required this.currencyCode,
    required this.balanceMinor,
  });

  final String id;
  final String name;
  final String currencyCode;

  /// The balance in minor units of [currencyCode], or null when Missing.
  final int? balanceMinor;
}

/// SPEC 4.4: the app reads one main currency.
const Currency portfolioMainCurrency = Currency.usd;

/// The account types in the Investments group (SPEC 6.6).
const Set<String> portfolioInvestmentAccountTypes = <String>{
  'brokerage',
  'equityplan',
};

/// X43: builds the view from the holding rows and the investment accounts.
///
/// This is a pure function so the Appendix A fixture and the vault path share
/// one calculation. A held holding with no value, or an investment account
/// with no balance, makes the total Missing.
PortfolioView preparePortfolio({
  required Currency mainCurrency,
  required LocalDate today,
  required List<PortfolioHoldingRead> rows,
  required List<PortfolioAccountRead> accounts,
  List<PortfolioRegularView> regularInvestments =
      const <PortfolioRegularView>[],
  List<PortfolioPoint> heroSeries = const <PortfolioPoint>[],
}) {
  final holdings = <PortfolioHoldingView>[];
  final values = <HoldingValue>[];
  final accountNames = <String, String>{
    for (final account in accounts) account.id: account.name,
  };
  var todayMissing = false;
  var previousMissing = false;
  var todayChange = Money.zero(mainCurrency);
  var previousTotal = Money.zero(mainCurrency);
  var estimated = false;
  String? priceDate;
  final byAccount = <String, int>{};
  var investedTotal = Money.zero(mainCurrency);
  var realisedYear = Money.zero(mainCurrency);
  var investedMissing = false;

  for (final row in rows) {
    final securityCurrency = Currency.of(row.security.currency);
    final transactions = _transactions(row);
    final book = buildPositions(
      transactions: transactions,
      currency: securityCurrency,
    );
    final invested = investedInMain(
      transactions: transactions,
      mainCurrency: mainCurrency,
      year: today.year,
      rateOn: (Currency currency, LocalDate date) =>
          _rateOn(row.fxHistory, currency, date),
    );
    if (invested.isMissing) {
      investedMissing = true;
    } else {
      investedTotal = investedTotal + invested.invested!;
      realisedYear = realisedYear + invested.realisedThisYear!;
    }
    final quantity = book.positions[row.security.id]?.quantity ?? Decimal.zero;
    if (quantity <= Decimal.zero) {
      // A sold holding is not held and contributes no change.
      continue;
    }

    final quote = row.quote;
    final price = quote == null ? null : Decimal.tryParse(quote.priceDecimal);
    final priceEstimated = quote != null && quote.date != today.toString();
    final rate = _rate(row.fx, today);
    final value = valueHolding(
      holdingId: row.holdingId,
      quantity: quantity,
      price: price,
      currency: securityCurrency,
      mainCurrency: mainCurrency,
      rate: rate?.rate,
      priceEstimated: priceEstimated,
      rateEstimated: rate?.estimated ?? false,
    );
    values.add(value);
    estimated = estimated || value.isEstimated;
    if (quote != null &&
        (priceDate == null || quote.date.compareTo(priceDate) > 0)) {
      priceDate = quote.date;
    }

    final previousQuote = row.previousQuote;
    final previousPrice = previousQuote == null
        ? null
        : Decimal.tryParse(previousQuote.priceDecimal);
    final previous = previousPrice == null
        ? null
        : valueHolding(
            holdingId: row.holdingId,
            quantity: quantity,
            price: previousPrice,
            currency: securityCurrency,
            mainCurrency: mainCurrency,
            rate: rate?.rate,
            priceEstimated: previousQuote!.date != today.toString(),
            rateEstimated: rate?.estimated ?? false,
          ).value;

    final change = value.value == null || previous == null
        ? null
        : value.value! - previous;
    if (value.value != null) {
      byAccount[row.accountId] =
          (byAccount[row.accountId] ?? 0) + value.value!.minor;
    }
    if (change == null) {
      todayMissing = true;
      previousMissing = true;
    } else {
      todayChange = todayChange + change;
      previousTotal = previousTotal + previous!;
    }

    if (value.isHeld) {
      holdings.add(
        PortfolioHoldingView(
          symbol: row.security.symbol,
          name: row.security.name,
          assetClass: row.security.assetClass,
          currencyCode: row.security.currency,
          value: value.value,
          todayChange: change,
          todayPercent: change == null || previous == null || previous.isZero
              ? null
              : Percent.fromFraction(
                  (change.toDecimal() / previous.toDecimal())
                      .toDecimal(scaleOnInfinitePrecision: 12),
                ),
          sector: row.security.sector,
          exchange: row.security.exchange,
          accountId: row.accountId,
          accountName: accountNames[row.accountId],
        ),
      );
    }
  }

  // The cash in each investment account is the account balance less the
  // holdings in it. It is added once (SPEC 4.5).
  var cash = Money.zero(mainCurrency);
  var cashMissing = false;
  for (final account in accounts) {
    final balanceMinor = account.balanceMinor;
    if (balanceMinor == null ||
        Currency.of(account.currencyCode) != mainCurrency) {
      cashMissing = true;
      continue;
    }
    final held = byAccount[account.id] ?? 0;
    final accountCash = Money.fromMinor(balanceMinor - held, mainCurrency);
    cash = cash + accountCash;
    if (!accountCash.isZero) {
      holdings.add(
        PortfolioHoldingView(
          symbol: 'Cash',
          name: account.name,
          assetClass: 'cash',
          currencyCode: mainCurrency.code,
          value: accountCash,
          accountId: account.id,
          accountName: account.name,
        ),
      );
    }
  }

  if (cashMissing) {
    investedMissing = true;
  } else {
    investedTotal = investedTotal + cash;
  }

  final portfolio = valueHoldings(values, mainCurrency);
  final totalMissing = portfolio.isMissing || cashMissing;
  final Money? total;
  if (totalMissing) {
    total = null;
  } else if (portfolio.total == null) {
    total = cash.isZero ? null : cash;
  } else {
    total = portfolio.total! + cash;
  }

  final Money? changeAmount = todayMissing || totalMissing ? null : todayChange;
  final Percent? changePercent = changeAmount == null || previousMissing
      ? null
      : previousTotal.isZero
          ? null
          : Percent.fromFraction(
              (changeAmount.toDecimal() / previousTotal.toDecimal())
                  .toDecimal(scaleOnInfinitePrecision: 12),
            );

  final Money? unrealised =
      total == null || investedMissing ? null : total - investedTotal;
  final Percent? unrealisedPercent = unrealised == null || investedTotal.isZero
      ? null
      : Percent.fromFraction(
          (unrealised.toDecimal() / investedTotal.toDecimal())
              .toDecimal(scaleOnInfinitePrecision: 12),
        );

  return PortfolioView(
    mainCurrency: mainCurrency,
    value: total,
    valueMissing: totalMissing,
    valueEstimated: estimated,
    todayChange: changeAmount,
    todayPercent: changePercent,
    unrealised: unrealised,
    unrealisedPercent: unrealisedPercent,
    realisedThisYear: investedMissing ? null : realisedYear,
    year: today.year,
    investedMissing: investedMissing,
    priceDate: priceDate == null ? null : LocalDate.tryParse(priceDate),
    holdings: holdings,
    regularInvestments: regularInvestments,
    heroSeries: heroSeries,
    currencies: _currencies(holdings, total, mainCurrency),
    largestSymbol: _largestSymbol(holdings, total),
    largestShare: _largestShare(holdings, total),
  );
}

/// The vault-backed X43 read.
final class SqlPortfolioGateway implements PortfolioGateway {
  SqlPortfolioGateway({
    required PortfolioRepository portfolio,
    required AccountRepository accounts,
    required ScheduleRepository schedules,
    required LocalDate Function() today,
    List<PortfolioPoint> heroSeries = const <PortfolioPoint>[],
  })  : _portfolio = portfolio,
        _accounts = accounts,
        _schedules = schedules,
        _today = today,
        _heroSeries = heroSeries;

  final PortfolioRepository _portfolio;
  final AccountRepository _accounts;
  final ScheduleRepository _schedules;
  final LocalDate Function() _today;

  /// The synthetic demo session (`P4-DEMO-PORTFOLIO`). The release path passes
  /// none until the app records a value history (`X43-PERIOD-HISTORY`).
  final List<PortfolioPoint> _heroSeries;

  @override
  Future<PortfolioView?> load() async {
    final today = _today();
    final rows = await _portfolio.holdings(
      mainCurrency: portfolioMainCurrency.code,
      asOf: today,
    );
    final accounts = <PortfolioAccountRead>[];
    for (final account in await _accounts.list()) {
      if (!portfolioInvestmentAccountTypes.contains(account.type)) {
        continue;
      }
      final balance = await _accounts.balanceAt(
        accountId: account.id,
        asOf: today.toString(),
      );
      accounts.add(
        PortfolioAccountRead(
          id: account.id,
          name: account.name,
          currencyCode: account.currency,
          balanceMinor: balance is KnownBalance ? balance.amount.minor : null,
        ),
      );
    }
    return preparePortfolio(
      mainCurrency: portfolioMainCurrency,
      today: today,
      rows: rows,
      accounts: accounts,
      regularInvestments: regularInvestmentsFor(
        await _schedules.list(),
        today: today,
      ),
      heroSeries: _heroSeries,
    );
  }
}

/// SCREENS X43: one row per repeating investment rule with its next date.
///
/// A rule with no date in the horizon stays listed with no date (Missing),
/// never an invented one. A scheduled vest joins when X49 lands.
List<PortfolioRegularView> regularInvestmentsFor(
  List<ScheduleRow> rules, {
  required LocalDate today,
  int horizonDays = 400,
}) {
  final out = <PortfolioRegularView>[];
  for (final rule in rules) {
    if (rule.kind != 'investment') {
      continue;
    }
    final start = LocalDate.parse(rule.startDate);
    final end = rule.endDate == null ? null : LocalDate.parse(rule.endDate!);
    LocalDate? next;
    if (rule.isOneOff) {
      if (start.compareTo(today) >= 0) {
        next = start;
      }
    } else if (rule.rrule != null) {
      final slots = RecurrenceRule.parse(rule.rrule!).slotsIn(
        DateRange(today, addDays(today, horizonDays)),
        start: start,
        end: end,
      );
      for (final slot in slots) {
        if (slot.compareTo(today) >= 0) {
          next = slot;
          break;
        }
      }
    }
    out.add(
      PortfolioRegularView(
        name: rule.name,
        currency: rule.currency,
        amountMinor: rule.amountMinor,
        date: next,
      ),
    );
  }
  out.sort((a, b) {
    final aDate = a.date;
    final bDate = b.date;
    if (aDate == null && bDate == null) {
      return a.name.compareTo(b.name);
    }
    if (aDate == null) {
      return 1;
    }
    if (bDate == null) {
      return -1;
    }
    final byDate = aDate.compareTo(bDate);
    return byDate != 0 ? byDate : a.name.compareTo(b.name);
  });
  return out;
}

List<PortfolioCurrencyView> _currencies(
  List<PortfolioHoldingView> holdings,
  Money? total,
  Currency mainCurrency,
) {
  if (total == null) {
    return const <PortfolioCurrencyView>[];
  }
  final byCode = <String, int>{};
  for (final holding in holdings) {
    final value = holding.value;
    if (value == null) {
      continue;
    }
    byCode[holding.currencyCode] =
        (byCode[holding.currencyCode] ?? 0) + value.minor;
  }
  // SCREENS X43: the largest currency first, then the code.
  final codes = byCode.keys.toList()
    ..sort((a, b) {
      final byValue = byCode[b]!.compareTo(byCode[a]!);
      return byValue != 0 ? byValue : a.compareTo(b);
    });
  final parts = <Decimal>[
    for (final code in codes)
      Money.fromMinor(byCode[code]!, mainCurrency).toDecimal(),
  ];
  final shares = Percent.split(parts, scale: 1);
  return <PortfolioCurrencyView>[
    for (var i = 0; i < codes.length; i++)
      PortfolioCurrencyView(
        code: codes[i],
        value: Money.fromMinor(byCode[codes[i]]!, mainCurrency),
        share: shares[i],
      ),
  ];
}

String? _largestSymbol(List<PortfolioHoldingView> holdings, Money? total) {
  final symbol = _largest(holdings, total)?.symbol;
  return symbol == 'Cash' ? null : symbol;
}

Percent? _largestShare(List<PortfolioHoldingView> holdings, Money? total) {
  final largest = _largest(holdings, total);
  if (largest == null || largest.value == null || total == null) {
    return null;
  }
  return Percent.fromFraction(
    (largest.value!.toDecimal() / total.toDecimal())
        .toDecimal(scaleOnInfinitePrecision: 12),
  );
}

PortfolioHoldingView? _largest(
  List<PortfolioHoldingView> holdings,
  Money? total,
) {
  if (total == null || total.isZero) {
    return null;
  }
  PortfolioHoldingView? best;
  for (final holding in holdings) {
    final value = holding.value;
    if (value == null) {
      continue;
    }
    if (best == null || value.minor > best.value!.minor) {
      best = holding;
    }
  }
  return best;
}

List<InvestmentTransaction> _transactions(PortfolioHoldingRead row) {
  final out = <InvestmentTransaction>[];
  for (final transaction in row.transactions) {
    final type = _type(transaction.type);
    if (type == null) {
      // A type the position engine does not model yet (interest, drip,
      // esppPurchase, fee, returnOfCapital, stakingReward) writes no trade.
      continue;
    }
    final currency = Currency.of(transaction.currency);
    out.add(
      InvestmentTransaction(
        id: transaction.id,
        type: type,
        date: LocalDate.parse(transaction.date),
        accountId: row.accountId,
        securityId: row.security.id,
        quantity: Decimal.parse(transaction.quantityDecimal),
        currency: currency,
        price: transaction.priceDecimal == null
            ? null
            : Decimal.tryParse(transaction.priceDecimal!),
        amount: transaction.amountMinor == null
            ? null
            : Money.fromMinor(transaction.amountMinor!, currency),
        fees: transaction.feeMinor == null
            ? null
            : Money.fromMinor(transaction.feeMinor!, currency),
        tax: transaction.taxMinor == null
            ? null
            : Money.fromMinor(transaction.taxMinor!, currency),
      ),
    );
  }
  return out;
}

_Rate? _rate(FxRateRow? row, LocalDate today) {
  if (row == null) {
    return null;
  }
  return _Rate(
    rate: ExchangeRate(
      base: Currency.of(row.baseCurrency),
      quote: Currency.of(row.quoteCurrency),
      rate: Decimal.parse(row.rateDecimal),
    ),
    estimated: row.date != today.toString(),
  );
}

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

InvestmentTransactionType? _type(String name) {
  for (final type in InvestmentTransactionType.values) {
    if (type.name == name) {
      return type;
    }
  }
  return null;
}

final class _Rate {
  const _Rate({required this.rate, required this.estimated});

  final ExchangeRate rate;
  final bool estimated;
}
