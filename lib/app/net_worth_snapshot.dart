// SPEC 4.7; NUM-001: one net worth snapshot at a date.
//
// The inputs for the four-part bridge. For every account and holding it
// carries the native value, quantity, price and rate at [date], or Missing.
// It writes nothing and invents no price or rate (SPEC 4.9).
//
// The gateway fetches the rows; [prepareNetWorthSnapshot] is pure, so the
// Appendix A fixture and the vault path share one calculation.
library;

import 'package:decimal/decimal.dart';

import '../core/dates.dart';
import '../core/money.dart';
import '../data/repositories/accounts.dart';
import '../data/repositories/investments.dart';
import '../data/repositories/portfolio.dart';
import '../data/repositories/prices.dart';
import '../domain/investments/position.dart';
import '../domain/investments/valuation.dart';
import '../domain/numbers/net_worth_snapshot.dart';
import '../domain/prices/exchange_rate.dart';

export '../domain/numbers/net_worth_snapshot.dart';

/// One account at a snapshot date.
final class SnapshotAccountRead {
  const SnapshotAccountRead({
    required this.id,
    required this.name,
    required this.kind,
    required this.currencyCode,
    required this.balanceMinor,
    this.rateToMain,
  });

  final String id;
  final String name;
  final SnapshotItemKind kind;
  final String currencyCode;

  /// The balance in [currencyCode], or null when Missing.
  final int? balanceMinor;

  /// The rate from [currencyCode] to the main currency, or null for the main
  /// currency and for a missing pair.
  final Decimal? rateToMain;

  bool get isLiability =>
      kind == SnapshotItemKind.loan || kind == SnapshotItemKind.card;
}

/// Values [accounts] and [holdings] at [date].
NetWorthSnapshot prepareNetWorthSnapshot({
  required LocalDate date,
  required Currency mainCurrency,
  required List<SnapshotAccountRead> accounts,
  required List<PortfolioHoldingRead> holdings,
}) {
  final items = <SnapshotItem>[
    for (final account in accounts) _account(account, mainCurrency),
    for (final row in holdings) ..._holding(row, date, mainCurrency),
  ];
  return NetWorthSnapshot(date: date, mainCurrency: mainCurrency, items: items);
}

SnapshotItem _account(SnapshotAccountRead account, Currency main) {
  final currency = Currency.of(account.currencyCode);
  final native = account.balanceMinor;
  int? mainMinor;
  if (native != null) {
    if (currency == main) {
      mainMinor = native;
    } else {
      final rate = account.rateToMain;
      if (rate != null) {
        mainMinor = Money.fromDecimal(
          Money.fromMinor(native, currency).toDecimal() * rate,
          main,
        ).minor;
      }
    }
  }
  return SnapshotItem(
    id: account.id,
    name: account.name,
    kind: account.kind,
    currencyCode: account.currencyCode,
    rateToMain: account.rateToMain,
    nativeMinor: native,
    mainMinor: mainMinor,
  );
}

List<SnapshotItem> _holding(
  PortfolioHoldingRead row,
  LocalDate date,
  Currency main,
) {
  final transactions = <InvestmentTransaction>[
    for (final transaction in row.transactions)
      if (transaction.date.compareTo(date.toString()) <= 0)
        _transaction(row, transaction),
  ];
  final securityCurrency = Currency.of(row.security.currency);
  final positions = buildPositions(
    transactions: transactions,
    currency: securityCurrency,
  ).positions.values;
  final price =
      row.quote == null ? null : Decimal.tryParse(row.quote!.priceDecimal);
  final rate = _rate(row.fx);
  final out = <SnapshotItem>[];
  for (final position in positions) {
    if (position.quantity <= Decimal.zero) {
      continue;
    }
    final value = valueHolding(
      holdingId: row.holdingId,
      quantity: position.quantity,
      price: price,
      currency: securityCurrency,
      mainCurrency: main,
      rate: rate,
    );
    final nativeMinor = price == null
        ? null
        : Money.fromDecimal(position.quantity * price, securityCurrency).minor;
    out.add(
      SnapshotItem(
        id: row.holdingId,
        name: row.security.symbol,
        kind: SnapshotItemKind.investment,
        currencyCode: row.security.currency,
        quantity: position.quantity,
        price: price,
        rateToMain: rate?.rate,
        nativeMinor: nativeMinor,
        mainMinor: value.value?.minor,
      ),
    );
  }
  return out;
}

ExchangeRate? _rate(FxRateRow? row) {
  if (row == null) {
    return null;
  }
  return ExchangeRate(
    base: Currency.of(row.baseCurrency),
    quote: Currency.of(row.quoteCurrency),
    rate: Decimal.parse(row.rateDecimal),
  );
}

InvestmentTransaction _transaction(
  PortfolioHoldingRead row,
  InvestmentTransactionRow transaction,
) {
  final currency = Currency.of(transaction.currency);
  return InvestmentTransaction(
    id: transaction.id,
    type: InvestmentTransactionType.values.firstWhere(
      (type) => type.name == transaction.type,
      orElse: () => InvestmentTransactionType.buy,
    ),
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
  );
}

/// Reads one net worth snapshot at a date.
abstract interface class NetWorthSnapshotGateway {
  Future<NetWorthSnapshot> at(LocalDate date);
}

/// Reads one snapshot at [date] from the vault.
final class SqlNetWorthSnapshotGateway implements NetWorthSnapshotGateway {
  SqlNetWorthSnapshotGateway({
    required AccountRepository accounts,
    required PortfolioRepository portfolio,
    required PriceRepository prices,
    required this.mainCurrency,
  })  : _accounts = accounts,
        _portfolio = portfolio,
        _prices = prices;

  final AccountRepository _accounts;
  final PortfolioRepository _portfolio;
  final PriceRepository _prices;
  final Currency mainCurrency;

  @override
  Future<NetWorthSnapshot> at(LocalDate date) async {
    final accountReads = <SnapshotAccountRead>[];
    for (final account in await _accounts.list()) {
      final balance = await _accounts.balanceAt(
        accountId: account.id,
        asOf: date.toString(),
      );
      final minor = balance is KnownBalance ? balance.amount.minor : null;
      final rate = account.currency == mainCurrency.code
          ? null
          : await _rateToMain(date, account.currency);
      accountReads.add(
        SnapshotAccountRead(
          id: account.id,
          name: account.name,
          kind: _kind(account),
          currencyCode: account.currency,
          balanceMinor: minor,
          rateToMain: rate,
        ),
      );
    }
    final holdings = await _portfolio.holdings(
      mainCurrency: mainCurrency.code,
      asOf: date,
    );
    return prepareNetWorthSnapshot(
      date: date,
      mainCurrency: mainCurrency,
      accounts: accountReads,
      holdings: holdings,
    );
  }

  /// Main units per one unit of [currency], from the local pair at [date].
  Future<Decimal?> _rateToMain(LocalDate date, String currency) async {
    final direct = await _prices.latestFx(
      baseCurrency: currency,
      quoteCurrency: mainCurrency.code,
      asOf: date,
    );
    if (direct != null) {
      return Decimal.tryParse(direct.rateDecimal);
    }
    final reverse = await _prices.latestFx(
      baseCurrency: mainCurrency.code,
      quoteCurrency: currency,
      asOf: date,
    );
    final rate = reverse == null ? null : Decimal.tryParse(reverse.rateDecimal);
    if (rate == null || rate <= Decimal.zero) {
      return null;
    }
    return (Decimal.one / rate).toDecimal(scaleOnInfinitePrecision: 12);
  }

  SnapshotItemKind _kind(AccountRow account) {
    if (account.type == 'card') {
      return SnapshotItemKind.card;
    }
    if (account.isLiability) {
      return SnapshotItemKind.loan;
    }
    if (account.type == 'brokerage' || account.type == 'equityplan') {
      return SnapshotItemKind.investment;
    }
    if (account.isLiquid) {
      return SnapshotItemKind.cash;
    }
    return SnapshotItemKind.valued;
  }
}
