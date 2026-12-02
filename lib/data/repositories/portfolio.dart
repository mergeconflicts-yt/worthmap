// SPEC 4.5, 12; DATABASE_DESIGN 4.4: the holding read behind the portfolio
// value.
//
// One live holding with its security, its authored transactions, its latest
// local quote on or before the value date, and the FX pair to the main
// currency. The read composes the investment and price repositories; it
// invents no trade, cost, price or rate. A missing quote or pair stays null,
// and the caller keeps the value Missing (SPEC 4.9).
//
// The pair is tried in both directions because a local rate may be recorded as
// USD/INR (84.00) or INR/USD; the caller converts only when the pair covers
// both currencies.
library;

import 'package:drift/drift.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../domain/returns/returns.dart';
import '../db/app_database.dart';
import 'investments.dart';
import 'prices.dart';

/// One holding and the inputs that value it.
final class PortfolioHoldingRead {
  const PortfolioHoldingRead({
    required this.holdingId,
    required this.accountId,
    required this.security,
    required this.transactions,
    this.quote,
    this.previousQuote,
    this.fx,
    this.fxHistory = const <FxRateRow>[],
  });

  final String holdingId;
  final String accountId;
  final SecurityRow security;

  /// The authored transactions, oldest first.
  final List<InvestmentTransactionRow> transactions;

  /// The latest local quote on or before the value date, or null.
  final ManualQuoteRow? quote;

  /// The quote before [quote] on or before the value date, or null.
  final ManualQuoteRow? previousQuote;

  /// The FX pair to the main currency, in either direction, or null.
  final FxRateRow? fx;

  /// Every recorded rate for the pair, oldest first, for the purchase-date
  /// cost basis. Empty for a main-currency security.
  final List<FxRateRow> fxHistory;
}

/// SPEC 4.5: the holding read for the portfolio value.
final class PortfolioRepository {
  PortfolioRepository({
    required AppDatabase db,
    required DateTime Function() clockUtc,
  })  : _db = db,
        _investments = InvestmentRepository(db: db, clockUtc: clockUtc),
        _prices = PriceRepository(db: db, clockUtc: clockUtc);

  final AppDatabase _db;
  final InvestmentRepository _investments;
  final PriceRepository _prices;

  /// Every live holding, by security symbol, with the inputs for [asOf].
  Future<List<PortfolioHoldingRead>> holdings({
    required String mainCurrency,
    required LocalDate asOf,
    String basis = 'unadjusted',
  }) async {
    final rows = await _db
        .customSelect(
          'SELECT h.id, h.account_id, h.security_id, s.symbol, s.exchange, '
          's.name, s.currency, s.type, s.asset_class, s.sector FROM holdings h '
          'JOIN securities s ON s.id = h.security_id '
          'WHERE h.deleted_at IS NULL AND s.deleted_at IS NULL '
          'ORDER BY s.symbol',
        )
        .get();

    final out = <PortfolioHoldingRead>[];
    for (final row in rows) {
      final holdingId = row.data['id'] as String;
      final security = SecurityRow(
        id: row.data['security_id'] as String,
        symbol: row.data['symbol'] as String,
        exchange: row.data['exchange'] as String,
        name: row.data['name'] as String,
        currency: row.data['currency'] as String,
        type: row.data['type'] as String,
        assetClass: row.data['asset_class'] as String,
        sector: row.data['sector'] as String?,
      );
      final quote = await _prices.latestManualQuote(
        securityId: security.id,
        asOf: asOf,
        basis: basis,
      );
      final previousQuote = await _prices.previousManualQuote(
        securityId: security.id,
        asOf: asOf,
        basis: basis,
      );
      final fx = await _fxToMain(
        mainCurrency: mainCurrency,
        currency: security.currency,
        asOf: asOf,
      );
      final List<FxRateRow> fxHistory;
      if (security.currency == mainCurrency) {
        fxHistory = const <FxRateRow>[];
      } else {
        final history = <FxRateRow>[
          ...await _prices.fxRatesFor(
            baseCurrency: mainCurrency,
            quoteCurrency: security.currency,
          ),
          ...await _prices.fxRatesFor(
            baseCurrency: security.currency,
            quoteCurrency: mainCurrency,
          ),
        ];
        history.sort((a, b) => a.date.compareTo(b.date));
        fxHistory = history;
      }
      out.add(
        PortfolioHoldingRead(
          holdingId: holdingId,
          accountId: row.data['account_id'] as String,
          security: security,
          transactions: await _investments.transactionsForHolding(holdingId),
          quote: quote,
          previousQuote: previousQuote,
          fx: fx,
          fxHistory: fxHistory,
        ),
      );
    }
    return out;
  }

  /// The external money in and out of the investment accounts since [from].
  ///
  /// A cash posting with kind `transfer` and no investment transaction on the
  /// same event is money that entered or left the portfolio from outside; a
  /// purchase is internal, because its cash and its shares are both in the
  /// portfolio. The sign is for the investor: a deposit is negative
  /// (SPEC 13.12).
  Future<List<ReturnFlow>> externalFlows({
    required Set<String> accountIds,
    required LocalDate from,
  }) async {
    if (accountIds.isEmpty) {
      return const <ReturnFlow>[];
    }
    final placeholders = List<String>.filled(accountIds.length, '?').join(', ');
    final rows = await _db.customSelect(
      'SELECT t.date, t.amount_minor, t.currency FROM transactions t '
      'WHERE t.deleted_at IS NULL AND t.kind = ? '
      'AND t.account_id IN ($placeholders) AND t.date >= ? '
      'AND NOT EXISTS (SELECT 1 FROM investment_transactions it '
      'WHERE it.event_id = t.event_id AND it.deleted_at IS NULL) '
      'ORDER BY t.date',
      variables: <Variable<Object>>[
        const Variable('transfer'),
        for (final id in accountIds) Variable(id),
        Variable(from.toString()),
      ],
    ).get();
    return <ReturnFlow>[
      for (final row in rows)
        ReturnFlow(
          date: LocalDate.parse(row.read<String>('date')),
          amount: Money.fromMinor(
            -row.read<int>('amount_minor'),
            Currency.of(row.read<String>('currency')),
          ),
        ),
    ];
  }

  /// Every local quote of one security, oldest first. The value history uses
  /// it to price a past date (`X43-PERIOD-HISTORY`).
  Future<List<ManualQuoteRow>> quotesFor({
    required String securityId,
    String basis = 'unadjusted',
  }) =>
      _prices.manualQuotesFor(securityId: securityId, basis: basis);

  Future<FxRateRow?> _fxToMain({
    required String mainCurrency,
    required String currency,
    required LocalDate asOf,
  }) async {
    if (currency == mainCurrency) {
      return null;
    }
    final direct = await _prices.latestFx(
      baseCurrency: mainCurrency,
      quoteCurrency: currency,
      asOf: asOf,
    );
    if (direct != null) {
      return direct;
    }
    return _prices.latestFx(
      baseCurrency: currency,
      quoteCurrency: mainCurrency,
      asOf: asOf,
    );
  }
}
