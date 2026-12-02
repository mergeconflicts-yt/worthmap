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
import '../domain/investments/allocation.dart';
import '../domain/investments/currency_effect.dart';
import '../domain/investments/dividends.dart';
import '../domain/investments/holding_detail.dart';
import '../domain/investments/invested.dart';
import '../domain/investments/position.dart';
import '../domain/investments/valuation.dart';
import '../domain/investments/value_history.dart';
import '../domain/periods/period_math.dart';
import '../domain/periods/period_range.dart';
import '../domain/prices/exchange_rate.dart';
import '../domain/returns/returns.dart';
import '../features/investments/allocation_models.dart';
import '../features/investments/dividend_models.dart';
import '../features/investments/gains_models.dart';
import '../features/investments/holding_detail_models.dart';
import '../features/investments/insights_models.dart';
import '../features/investments/portfolio_models.dart';
import 'portfolio_history.dart';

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
  List<PortfolioHistoryPoint> history = const <PortfolioHistoryPoint>[],
  List<ReturnFlow> flows = const <ReturnFlow>[],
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
    final transactions = investmentTransactionsFor(row);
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
          holdingId: row.holdingId,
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
    history: history,
    flows: flows,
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
    final accountIds = <String>{};
    for (final account in await _accounts.list()) {
      if (!portfolioInvestmentAccountTypes.contains(account.type)) {
        continue;
      }
      accountIds.add(account.id);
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

    // X43-PERIOD-HISTORY: month ends and today, then the external flows of
    // the same span. A date with a Missing cash or price stays Missing.
    final dates = portfolioHistoryDates(today);
    final inputs = <PortfolioHistoryInput>[
      for (final row in rows)
        PortfolioHistoryInput(
          holding: row,
          quotes: await _portfolio.quotesFor(securityId: row.security.id),
        ),
    ];
    final cashByDate = <LocalDate, Money?>{};
    for (final date in dates) {
      cashByDate[date] = await _cashAt(accountIds, date);
    }
    final history = preparePortfolioHistory(
      inputs: inputs,
      mainCurrency: portfolioMainCurrency,
      dates: dates,
      cashAt: (LocalDate date) => cashByDate[date],
    );
    final flows = await _portfolio.externalFlows(
      accountIds: accountIds,
      from: dates.isEmpty ? today : dates.first,
    );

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
      history: history,
      flows: flows,
    );
  }

  /// The cash of every investment account on [date], or null when one account
  /// has no balance for it.
  Future<Money?> _cashAt(Set<String> accountIds, LocalDate date) async {
    var total = Money.zero(portfolioMainCurrency);
    for (final id in accountIds) {
      final balance = await _accounts.balanceAt(
        accountId: id,
        asOf: date.toString(),
      );
      if (balance is! KnownBalance) {
        return null;
      }
      total = total + balance.amount;
    }
    return total;
  }
}

/// The history dates: the last 12 month ends plus today, oldest first.
List<LocalDate> portfolioHistoryDates(LocalDate today) {
  final dates = <LocalDate>[];
  // Five years of month ends: X43 needs one year and X43g reaches back five.
  for (var back = 60; back >= 1; back -= 1) {
    final month = DateTime(today.year, today.month - back + 1, 1);
    final end = DateTime(month.year, month.month + 1, 0);
    dates.add(LocalDate(end.year, end.month, end.day));
  }
  if (dates.every((LocalDate date) => date.compareTo(today) != 0)) {
    dates.add(today);
  }
  return dates;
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

/// The authored transactions of [row] in the position engine model.
List<InvestmentTransaction> investmentTransactionsFor(
  PortfolioHoldingRead row,
) {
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

/// X44 (SPEC 4.5, 6.7; SCREENS X44): the prepared holding, or null when the
/// holding is not held.
abstract interface class HoldingDetailGateway {
  Future<HoldingDetailView?> load(String holdingId);
}

/// The release default until the vault composition supplies the read.
final class UnavailableHoldingDetailGateway implements HoldingDetailGateway {
  const UnavailableHoldingDetailGateway();

  @override
  Future<HoldingDetailView?> load(String holdingId) async => null;
}

/// SCREENS X44: builds the view from the holding row and its quotes.
///
/// This is a pure function so the tests and the vault path share one
/// calculation. Every fact is available or Missing on its own: a missing
/// price, rate, portfolio total or net worth total makes only its own number
/// Missing (SPEC 4.3).
HoldingDetailView prepareHoldingDetail({
  required Currency mainCurrency,
  required LocalDate today,
  required PortfolioHoldingRead row,
  required List<ManualQuoteRow> quotes,
  Money? portfolioValue,
  Money? netWorth,
  String accountName = '',
}) {
  final currency = Currency.of(row.security.currency);
  final transactions = investmentTransactionsFor(row);
  final book = buildPositions(transactions: transactions, currency: currency);
  final position = book.positions[row.security.id];
  final quantity = position?.quantity ?? Decimal.zero;
  final invested = investedInMain(
    transactions: transactions,
    mainCurrency: mainCurrency,
    year: today.year,
    rateOn: (Currency code, LocalDate date) =>
        _rateOn(row.fxHistory, code, date),
  );
  final rate = _rate(row.fx, today);
  final quote = row.quote;
  final price = quote == null ? null : Decimal.tryParse(quote.priceDecimal);
  final value = valueHolding(
    holdingId: row.holdingId,
    quantity: quantity,
    price: price,
    currency: currency,
    mainCurrency: mainCurrency,
    rate: rate?.rate,
    priceEstimated: quote != null && quote.date != today.toString(),
    rateEstimated: rate?.estimated ?? false,
  );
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
          currency: currency,
          mainCurrency: mainCurrency,
          rate: rate?.rate,
          priceEstimated: previousQuote!.date != today.toString(),
          rateEstimated: rate?.estimated ?? false,
        ).value;
  final todayChange =
      value.value == null || previous == null ? null : value.value! - previous;
  final todayPercent =
      todayChange == null || previous == null || previous.isZero
          ? null
          : Percent.fromFraction(
              (todayChange.toDecimal() / previous.toDecimal())
                  .toDecimal(scaleOnInfinitePrecision: 12),
            );

  final observations = <PriceObservation>[
    for (final quote in quotes)
      if (quote.currency == row.security.currency)
        if (LocalDate.tryParse(quote.date) case final date?)
          PriceObservation(
            date: date,
            price: Decimal.parse(quote.priceDecimal),
          ),
  ];
  final series = <HoldingPeriod, HoldingChartSeries>{
    for (final period in HoldingPeriod.values)
      period: _chartSeries(
        holdingPriceSeries(
          observations: observations,
          period: period,
          today: today,
          currency: currency,
        ),
        currency,
      ),
  };
  final yearSeries = series[HoldingPeriod.oneYear]!;

  final dividends =
      _dividendsInMain(book.dividends, currency, mainCurrency, rate);
  final unrealised = value.value == null || invested.invested == null
      ? null
      : value.value! - invested.invested!;
  final unrealisedPercent = unrealised == null ||
          invested.invested == null ||
          invested.invested!.isZero
      ? null
      : Percent.fromFraction(
          (unrealised.toDecimal() / invested.invested!.toDecimal())
              .toDecimal(scaleOnInfinitePrecision: 12),
        );

  return HoldingDetailView(
    accountId: row.accountId,
    securityId: row.security.id,
    symbol: row.security.symbol,
    name: row.security.name,
    exchange: row.security.exchange,
    currency: currency,
    mainCurrency: mainCurrency,
    quantity: quantity,
    price: price,
    value: value.value,
    todayChange: todayChange,
    todayPercent: todayPercent,
    yearChange: yearSeries.change,
    yearPercent: yearSeries.changePercent,
    invested: invested.invested,
    unrealised: unrealised,
    unrealisedPercent: unrealisedPercent,
    realisedAllTime: invested.realisedAllTime,
    dividends: dividends,
    ofInvestments: _shareOf(value.value, portfolioValue),
    ofNetWorth: _shareOf(value.value, netWorth),
    averageCost: position?.averageCost,
    priceDate: quote == null ? null : LocalDate.tryParse(quote.date),
    isEstimated: value.isEstimated,
    sector: row.security.sector,
    accountName: accountName,
    lots: holdingLots(transactions),
    origins: holdingOrigins(transactions),
    series: series,
  );
}

HoldingChartSeries _chartSeries(
  HoldingPriceSeries series,
  Currency currency,
) =>
    HoldingChartSeries(
      points: <HoldingChartPoint>[
        for (final point in series.points)
          HoldingChartPoint(
            date: point.date,
            price: Money.fromDecimal(point.price, currency),
          ),
      ],
      change: series.change,
      changePercent: series.changePercent,
    );

Money? _dividendsInMain(
  Money dividends,
  Currency currency,
  Currency mainCurrency,
  _Rate? rate,
) {
  if (currency == mainCurrency) {
    return dividends;
  }
  return rate?.rate.convert(dividends, mainCurrency);
}

Percent? _shareOf(Money? part, Money? whole) {
  if (part == null || whole == null || whole.isZero) {
    return null;
  }
  return Percent.fromFraction(
    (part.toDecimal() / whole.toDecimal()).toDecimal(
      scaleOnInfinitePrecision: 12,
    ),
  );
}

/// The vault-backed X44 read. It reads one holding of the current portfolio.
final class SqlHoldingDetailGateway implements HoldingDetailGateway {
  SqlHoldingDetailGateway({
    required PortfolioRepository portfolio,
    required PriceRepository prices,
    required AccountRepository accounts,
    required LocalDate Function() today,
    required Future<Money?> Function() portfolioValue,
    required Future<Money?> Function() netWorth,
  })  : _portfolio = portfolio,
        _prices = prices,
        _accounts = accounts,
        _today = today,
        _portfolioValue = portfolioValue,
        _netWorth = netWorth;

  final PortfolioRepository _portfolio;
  final PriceRepository _prices;
  final AccountRepository _accounts;
  final LocalDate Function() _today;
  final Future<Money?> Function() _portfolioValue;
  final Future<Money?> Function() _netWorth;

  @override
  Future<HoldingDetailView?> load(String holdingId) async {
    final today = _today();
    final rows = await _portfolio.holdings(
      mainCurrency: portfolioMainCurrency.code,
      asOf: today,
    );
    PortfolioHoldingRead? row;
    for (final candidate in rows) {
      if (candidate.holdingId == holdingId) {
        row = candidate;
        break;
      }
    }
    if (row == null) {
      return null;
    }
    final quotes = await _prices.manualQuotesFor(
      securityId: row.security.id,
    );
    var accountName = '';
    for (final account in await _accounts.list()) {
      if (account.id == row.accountId) {
        accountName = account.name;
        break;
      }
    }
    return prepareHoldingDetail(
      mainCurrency: portfolioMainCurrency,
      today: today,
      row: row,
      quotes: quotes,
      portfolioValue: await _portfolioValue(),
      netWorth: await _netWorth(),
      accountName: accountName,
    );
  }
}

/// X43e (SPEC 4.5, 6.7; SCREENS X43e): the gains read, or null when it is not
/// available.
abstract interface class GainsGateway {
  Future<GainsView?> load();
}

/// The release default until the vault composition supplies the read.
final class UnavailableGainsGateway implements GainsGateway {
  const UnavailableGainsGateway();

  @override
  Future<GainsView?> load() async => null;
}

/// X43e: builds the gains view from the holding rows.
///
/// This is a pure function so the tests and the vault path share one
/// calculation. A missing price, rate or balance makes only its own figure
/// Missing, never zero (SPEC 4.3). Cash is named and left out of the gains
/// (SCREENS X43e).
GainsView prepareGains({
  required Currency mainCurrency,
  required LocalDate today,
  required List<PortfolioHoldingRead> rows,
  Money? portfolioValue,
}) {
  final gains = <HoldingGain>[];
  final salesYear = <SaleView>[];
  final salesAll = <SaleView>[];
  var valueMinor = 0;
  var valueMissing = false;
  var investedMinor = 0;
  var investedMissing = false;
  var realisedYearMinor = 0;
  var realisedYearMissing = false;
  var realisedAllMinor = 0;
  var realisedAllMissing = false;
  var dividendsYear = Money.zero(mainCurrency);
  var dividendsAll = Money.zero(mainCurrency);
  var feesYear = Money.zero(mainCurrency);
  var feesAll = Money.zero(mainCurrency);
  var dividendsMissing = false;
  var feesMissing = false;
  var lots = 0;
  var lotsOverYear = 0;
  var splitsThisYear = 0;
  final oneYearAgo = _yearsBefore(today, 1);

  for (final row in rows) {
    final currency = Currency.of(row.security.currency);
    final transactions = investmentTransactionsFor(row);
    final book = buildPositions(transactions: transactions, currency: currency);
    final quantity = book.positions[row.security.id]?.quantity ?? Decimal.zero;
    final invested = investedInMain(
      transactions: transactions,
      mainCurrency: mainCurrency,
      year: today.year,
      rateOn: (Currency code, LocalDate date) =>
          _rateOn(row.fxHistory, code, date),
    );
    final rate = _rate(row.fx, today);

    final totals = investmentFlowTotals(
      transactions: transactions,
      mainCurrency: mainCurrency,
      year: today.year,
      rateOn: (Currency code, LocalDate date) =>
          _rateOn(row.fxHistory, code, date),
    );
    if (totals.dividends == null || totals.dividendsAllTime == null) {
      dividendsMissing = true;
    } else {
      dividendsYear = dividendsYear + totals.dividends!;
      dividendsAll = dividendsAll + totals.dividendsAllTime!;
    }
    if (totals.fees == null || totals.feesAllTime == null) {
      feesMissing = true;
    } else {
      feesYear = feesYear + totals.fees!;
      feesAll = feesAll + totals.feesAllTime!;
    }

    if (invested.realisedThisYear == null || invested.realisedAllTime == null) {
      realisedYearMissing = true;
      realisedAllMissing = true;
    } else {
      realisedYearMinor += invested.realisedThisYear!.minor;
      realisedAllMinor += invested.realisedAllTime!.minor;
    }
    for (final sale in invested.sales) {
      final view = SaleView(
        symbol: row.security.symbol,
        date: sale.date,
        quantity: sale.quantity,
        gain: sale.gain,
      );
      salesAll.add(view);
      if (sale.date.year == today.year) {
        salesYear.add(view);
      }
    }

    for (final transaction in transactions) {
      if (transaction.type == InvestmentTransactionType.split &&
          transaction.date.year == today.year) {
        splitsThisYear++;
      }
    }

    if (quantity <= Decimal.zero) {
      // A sold holding keeps no gain today and no lot held now.
      continue;
    }

    final quote = row.quote;
    final price = quote == null ? null : Decimal.tryParse(quote.priceDecimal);
    final value = valueHolding(
      holdingId: row.holdingId,
      quantity: quantity,
      price: price,
      currency: currency,
      mainCurrency: mainCurrency,
      rate: rate?.rate,
      priceEstimated: quote != null && quote.date != today.toString(),
      rateEstimated: rate?.estimated ?? false,
    );
    if (value.value == null) {
      valueMissing = true;
    } else {
      valueMinor += value.value!.minor;
    }
    final investedMain = invested.invested;
    if (investedMain == null) {
      investedMissing = true;
    } else {
      investedMinor += investedMain.minor;
    }
    final gain = value.value == null || investedMain == null
        ? null
        : value.value! - investedMain;
    gains.add(
      HoldingGain(
        symbol: row.security.symbol,
        name: row.security.name,
        value: value.value,
        invested: investedMain,
        gain: gain,
        gainPercent: gain == null || investedMain == null || investedMain.isZero
            ? null
            : Percent.fromFraction(
                (gain.toDecimal() / investedMain.toDecimal())
                    .toDecimal(scaleOnInfinitePrecision: 12),
              ),
      ),
    );
    for (final lot in holdingLots(transactions)) {
      lots++;
      if (lot.date.compareTo(oneYearAgo) <= 0) {
        lotsOverYear++;
      }
    }
  }

  gains.sort((a, b) {
    final aGain = a.gain?.minor;
    final bGain = b.gain?.minor;
    if (aGain == null && bGain == null) {
      return a.symbol.compareTo(b.symbol);
    }
    if (aGain == null) {
      return 1;
    }
    if (bGain == null) {
      return -1;
    }
    return bGain.compareTo(aGain);
  });

  final Money? value =
      valueMissing ? null : Money.fromMinor(valueMinor, mainCurrency);
  final Money? invested =
      investedMissing ? null : Money.fromMinor(investedMinor, mainCurrency);
  final Money? unrealised =
      value == null || invested == null ? null : value - invested;
  final Money? cash =
      value == null || portfolioValue == null ? null : portfolioValue - value;

  return GainsView(
    currency: mainCurrency,
    year: today.year,
    value: value,
    invested: invested,
    unrealised: unrealised,
    unrealisedPercent: unrealised == null || invested == null || invested.isZero
        ? null
        : Percent.fromFraction(
            (unrealised.toDecimal() / invested.toDecimal())
                .toDecimal(scaleOnInfinitePrecision: 12),
          ),
    realisedThisYear: realisedYearMissing
        ? null
        : Money.fromMinor(realisedYearMinor, mainCurrency),
    realisedAllTime: realisedAllMissing
        ? null
        : Money.fromMinor(realisedAllMinor, mainCurrency),
    dividendsThisYear: dividendsMissing ? null : dividendsYear,
    dividendsAllTime: dividendsMissing ? null : dividendsAll,
    feesThisYear: feesMissing ? null : feesYear,
    feesAllTime: feesMissing ? null : feesAll,
    holdings: gains,
    salesThisYear: salesYear,
    salesAllTime: salesAll,
    lots: lots,
    lotsOverOneYear: lotsOverYear,
    cash: cash,
    splitsThisYear: splitsThisYear,
  );
}

LocalDate _yearsBefore(LocalDate date, int years) {
  final year = date.year - years;
  final day = date.day > LocalDate.daysInMonth(year, date.month)
      ? LocalDate.daysInMonth(year, date.month)
      : date.day;
  return LocalDate(year, date.month, day);
}

/// The vault-backed X43e read.
final class SqlGainsGateway implements GainsGateway {
  SqlGainsGateway({
    required PortfolioRepository portfolio,
    required LocalDate Function() today,
    required Future<Money?> Function() portfolioValue,
  })  : _portfolio = portfolio,
        _today = today,
        _portfolioValue = portfolioValue;

  final PortfolioRepository _portfolio;
  final LocalDate Function() _today;
  final Future<Money?> Function() _portfolioValue;

  @override
  Future<GainsView?> load() async {
    final today = _today();
    final rows = await _portfolio.holdings(
      mainCurrency: portfolioMainCurrency.code,
      asOf: today,
    );
    return prepareGains(
      mainCurrency: portfolioMainCurrency,
      today: today,
      rows: rows,
      portfolioValue: await _portfolioValue(),
    );
  }
}

/// X43f (SPEC 4.5; SCREENS X43f): the dividends read, or null when it is not
/// available.
abstract interface class DividendsGateway {
  Future<DividendsView?> load();
}

/// The release default until the vault composition supplies the read.
final class UnavailableDividendsGateway implements DividendsGateway {
  const UnavailableDividendsGateway();

  @override
  Future<DividendsView?> load() async => null;
}

/// X43f: builds the dividends view from the holding rows.
///
/// The monthly totals and the estimate come from `dividendsSummary`; the
/// holdings keep their recorded dividends and their yield on cost. A holding
/// with no recorded dividend in the year is not listed.
DividendsView prepareDividends({
  required Currency mainCurrency,
  required LocalDate today,
  required List<PortfolioHoldingRead> rows,
}) {
  final transactions = <InvestmentTransaction>[];
  final investedBySecurity = <String, Money?>{};
  final fxBySecurity = <String, List<FxRateRow>>{};
  final securityBySymbol = <String, ({String symbol, String name})>{};
  for (final row in rows) {
    final rowTransactions = investmentTransactionsFor(row);
    transactions.addAll(rowTransactions);
    if (rowTransactions.isNotEmpty) {
      final invested = investedInMain(
        transactions: rowTransactions,
        mainCurrency: mainCurrency,
        year: today.year,
        rateOn: (Currency code, LocalDate date) =>
            _rateOn(row.fxHistory, code, date),
      );
      investedBySecurity[row.security.id] = invested.invested;
      fxBySecurity[row.security.id] = row.fxHistory;
      securityBySymbol[row.security.id] = (
        symbol: row.security.symbol,
        name: row.security.name,
      );
    }
  }

  final summary = dividendsSummary(
    transactions: transactions,
    mainCurrency: mainCurrency,
    today: today,
    rateOn: (String securityId, Currency code, LocalDate date) =>
        _rateOn(fxBySecurity[securityId] ?? const <FxRateRow>[], code, date),
  );

  final holdings = <HoldingDividend>[
    for (final entry in summary.bySecurity.entries)
      if (securityBySymbol[entry.key] case final security?)
        HoldingDividend(
          symbol: security.symbol,
          name: security.name,
          dividends: entry.value,
          invested: investedBySecurity[entry.key],
          yieldOnCost: yieldOnCost(entry.value, investedBySecurity[entry.key]),
        ),
  ]..sort((a, b) => b.dividends!.minor.compareTo(a.dividends!.minor));

  return DividendsView(
    currency: mainCurrency,
    year: today.year,
    months: summary.months,
    receivedThisYear: summary.receivedThisYear,
    last12Months: summary.last12Months,
    expectedNext6Months: summary.expectedNext6Months,
    holdings: holdings,
  );
}

/// The vault-backed X43f read.
final class SqlDividendsGateway implements DividendsGateway {
  SqlDividendsGateway({
    required PortfolioRepository portfolio,
    required LocalDate Function() today,
  })  : _portfolio = portfolio,
        _today = today;

  final PortfolioRepository _portfolio;
  final LocalDate Function() _today;

  @override
  Future<DividendsView?> load() async {
    final today = _today();
    final rows = await _portfolio.holdings(
      mainCurrency: portfolioMainCurrency.code,
      asOf: today,
    );
    return prepareDividends(
      mainCurrency: portfolioMainCurrency,
      today: today,
      rows: rows,
    );
  }
}

/// X43h (SPEC 4.5, 6.7; SCREENS X43h): the insights read, or null when it is
/// not available.
abstract interface class InsightsGateway {
  Future<InsightsView?> load();
}

/// The release default until the vault composition supplies the read.
final class UnavailableInsightsGateway implements InsightsGateway {
  const UnavailableInsightsGateway();

  @override
  Future<InsightsView?> load() async => null;
}

/// X43h: builds the insights from the holding rows and the prepared portfolio.
///
/// The currency effect uses the first purchase rate of the shares held now
/// (DECISIONS `X43H-CURRENCY-EFFECT`). The money added each month is the sum
/// of the recorded regular investment rules (DECISIONS `X43H-MONEY-ADDED`).
InsightsView prepareInsights({
  required Currency mainCurrency,
  required LocalDate today,
  required List<PortfolioHoldingRead> rows,
  required PortfolioView portfolio,
}) {
  final gains = prepareGains(
    mainCurrency: mainCurrency,
    today: today,
    rows: rows,
    portfolioValue: portfolio.value,
  );

  final movers = <InsightMover>[
    for (final holding in portfolio.holdings)
      if (holding.assetClass != 'cash' &&
          holding.value != null &&
          holding.todayPercent != null)
        InsightMover(
          symbol: holding.symbol,
          todayPercent: holding.todayPercent,
        ),
  ]..sort(
      (a, b) => b.todayPercent!.value.abs().compareTo(
            a.todayPercent!.value.abs(),
          ),
    );

  final largest = portfolio.largestSymbol;
  final largestShare = portfolio.largestShare;

  final currencies = allocationFor(
    portfolio,
    AllocationGrouping.currency,
  ).groups;

  var effectMissing = false;
  var effectMinor = 0;
  final effectCurrencies = <String>[];
  for (final row in rows) {
    final securityCurrency = Currency.of(row.security.currency);
    if (securityCurrency == mainCurrency) {
      continue;
    }
    final transactions = investmentTransactionsFor(row);
    final book = buildPositions(
      transactions: transactions,
      currency: securityCurrency,
    );
    final quantity = book.positions[row.security.id]?.quantity ?? Decimal.zero;
    if (quantity <= Decimal.zero) {
      continue;
    }
    effectCurrencies.add(securityCurrency.code);
    final price =
        row.quote == null ? null : Decimal.tryParse(row.quote!.priceDecimal);
    final effect = currencyEffectOf(
      transactions: transactions,
      quantity: quantity,
      price: price,
      securityCurrency: securityCurrency,
      mainCurrency: mainCurrency,
      rateOn: (Currency code, LocalDate date) =>
          _rateOn(row.fxHistory, code, date),
      rateToday: _rate(row.fx, today)?.rate,
    );
    if (effect.amount == null) {
      effectMissing = true;
    } else {
      effectMinor += effect.amount!.minor;
    }
  }

  var monthlyMinor = 0;
  var monthlyFound = false;
  final monthlyNames = <String>[];
  for (final rule in portfolio.regularInvestments) {
    final amount = rule.amountMinor;
    if (amount == null || rule.currency != mainCurrency.code) {
      continue;
    }
    monthlyMinor += amount;
    monthlyFound = true;
    monthlyNames.add(rule.name);
  }

  return InsightsView(
    currency: mainCurrency,
    year: today.year,
    movers: movers.take(2).toList(),
    largestSymbol: largest,
    largestShare: largestShare,
    currencies: currencies,
    currencyEffect:
        effectMissing ? null : Money.fromMinor(effectMinor, mainCurrency),
    effectCurrencies: effectCurrencies,
    monthlyAdded:
        monthlyFound ? Money.fromMinor(monthlyMinor, mainCurrency) : null,
    monthlyNames: monthlyNames,
    lots: gains.lots,
    lotsOverOneYear: gains.lotsOverOneYear,
    feesThisYear: gains.feesThisYear,
    splitsThisYear: gains.splitsThisYear,
  );
}

/// The vault-backed X43h read.
final class SqlInsightsGateway implements InsightsGateway {
  SqlInsightsGateway({
    required PortfolioRepository portfolio,
    required PortfolioGateway portfolioView,
    required LocalDate Function() today,
  })  : _portfolio = portfolio,
        _portfolioView = portfolioView,
        _today = today;

  final PortfolioRepository _portfolio;
  final PortfolioGateway _portfolioView;
  final LocalDate Function() _today;

  @override
  Future<InsightsView?> load() async {
    final today = _today();
    final portfolio = await _portfolioView.load();
    if (portfolio == null) {
      return null;
    }
    final rows = await _portfolio.holdings(
      mainCurrency: portfolioMainCurrency.code,
      asOf: today,
    );
    return prepareInsights(
      mainCurrency: portfolioMainCurrency,
      today: today,
      rows: rows,
      portfolio: portfolio,
    );
  }
}
