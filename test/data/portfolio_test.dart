// SPEC 4.5, 12; DATABASE_DESIGN 4.4: one holding read for the portfolio value.
//
// The read returns each live holding with its security, its authored
// transactions, its latest local quote on or before the date, and the FX pair
// to the main currency. A missing quote or pair stays null (Missing). The read
// composes the investment and price repositories; it invents no trade, cost or
// price.

import 'package:contour/core/dates.dart';
import 'package:contour/data/db/db.dart';
import 'package:contour/data/repositories/investments.dart';
import 'package:contour/data/repositories/portfolio.dart';
import 'package:contour/data/repositories/prices.dart';
import 'package:contour/data/repositories/write_plan.dart';
import 'package:flutter_test/flutter_test.dart';

String _id(int n) =>
    '00000000-0000-7000-8000-${n.toRadixString(16).padLeft(12, '0')}';

const String _account = '00000000-0000-7000-8000-0000000000a1';
const String _receipt = '00000000-0000-7000-8000-0000000000f0';

void main() {
  late Vault vault;
  late CommandRepository commands;
  late InvestmentRepository investments;
  late PriceRepository prices;
  late PortfolioRepository portfolio;
  var nextId = 800;
  var nowMs = 1700000000000;

  setUp(() async {
    vault = await Vault.openInMemory(
      cipher: const UnverifiedOpenCipher(),
      keySource: () => 'ff' * 32,
      dbEpochFactory: () => '00000000-0000-7000-8000-000000000001',
    );
    commands = CommandRepository(
      db: vault.database,
      clockUtc: () => DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true),
      newOperationId: () => _id(90 + nextId++),
    );
    investments = InvestmentRepository(
      db: vault.database,
      clockUtc: () => DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true),
    );
    prices = PriceRepository(
      db: vault.database,
      clockUtc: () => DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true),
    );
    portfolio = PortfolioRepository(
      db: vault.database,
      clockUtc: () => DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true),
    );
    await vault.database.customStatement(
      "INSERT INTO currencies (code, minor_digits) VALUES ('USD', 2)",
    );
    await vault.database.customStatement(
      "INSERT INTO currencies (code, minor_digits) VALUES ('INR', 2)",
    );
    await vault.database.customStatement(
      'INSERT INTO operation_intents (operation_id, command_type, '
      'payload_digest, payload_version, draft_id, submitted_at, state, '
      "state_version) VALUES (?, 'seed', randomblob(32), 1, NULL, 0, "
      "'committed', 1)",
      [_receipt],
    );
    await vault.database.customStatement(
      'INSERT INTO operation_receipts (operation_id, commit_sequence, '
      "committed_at, result_version, result_json) VALUES (?, 1000, 0, 1, '{}')",
      [_receipt],
    );
    await vault.database.customStatement(
      'INSERT INTO financial_events (id, created_at, updated_at, deleted_at, '
      'revision, event_type, date, operation_id, supersedes_event_id) '
      "VALUES (?, ?, ?, NULL, 1, 'investment', '2026-10-13', ?, NULL)",
      [_id(nextId++), nowMs, nowMs, _receipt],
    );
    await vault.database.customStatement(
      'INSERT INTO accounts (id, created_at, updated_at, deleted_at, '
      'revision, name, type, currency, institution, is_liability, is_liquid, '
      'include_in_net_worth, archived) '
      "VALUES (?, ?, ?, NULL, 1, 'Brokerage', 'brokerage', 'USD', NULL, 0, 0, "
      '1, 0)',
      [_account, nowMs, nowMs],
    );
  });

  tearDown(() async {
    await commands.dispose();
    await vault.close();
  });

  Future<void> run(WritePlan plan) async {
    final operation = _id(90 + nextId++);
    await commands.prepare(
      operationId: operation,
      commandType: 'portfolio.seed',
      draftId: _id(90 + nextId++),
      formType: 'portfolio',
      payloadJson: '{"v":1}',
      payloadVersion: 1,
      codecVersion: 1,
      schemaVersion: 1,
    );
    await commands.execute(
      operationId: operation,
      changes: plan.changes,
      effects: plan.apply,
      resultJson: '{}',
    );
  }

  Future<String> seedHolding({
    required String symbol,
    required String currency,
    required String price,
    String assetClass = 'stocks',
  }) async {
    final securityId = _id(nextId++);
    final holdingId = _id(nextId++);
    await run(
      investments.planCreateSecurity(
        id: securityId,
        symbol: symbol,
        exchange: currency == 'USD' ? 'US' : 'NSE',
        name: symbol,
        currency: currency,
        type: 'stock',
        assetClass: assetClass,
      ),
    );
    await run(
      investments.planCreateHolding(
        id: holdingId,
        accountId: _account,
        securityId: securityId,
      ),
    );
    final eventId = _id(nextId++);
    await vault.database.customStatement(
      'INSERT INTO financial_events (id, created_at, updated_at, deleted_at, '
      'revision, event_type, date, operation_id, supersedes_event_id) '
      "VALUES (?, ?, ?, NULL, 1, 'investment', '2026-10-01', ?, NULL)",
      [eventId, nowMs, nowMs, _receipt],
    );
    await run(
      investments.planSaveTransaction(
        id: _id(nextId++),
        holdingId: holdingId,
        eventId: eventId,
        date: '2026-10-01',
        type: 'buy',
        quantityDecimal: '10',
        priceDecimal: price,
        currency: currency,
      ),
    );
    nowMs += 1000;
    await run(
      prices.planSaveManualQuote(
        id: _id(nextId++),
        securityId: securityId,
        date: '2026-10-13',
        priceDecimal: price,
        currency: currency,
      ),
    );
    return holdingId;
  }

  test('a holding read returns its security, trades, quote and FX pair',
      () async {
    final holdingId = await seedHolding(
      symbol: 'FLEXI',
      currency: 'INR',
      price: '80.00',
    );
    nowMs += 1000;
    await run(
      prices.planSaveFxRate(
        id: _id(nextId++),
        baseCurrency: 'USD',
        quoteCurrency: 'INR',
        date: '2026-01-02',
        rateDecimal: '82.00',
      ),
    );
    nowMs += 1000;
    await run(
      prices.planSaveFxRate(
        id: _id(nextId++),
        baseCurrency: 'USD',
        quoteCurrency: 'INR',
        date: '2026-10-13',
        rateDecimal: '84.00',
      ),
    );

    final rows = await portfolio.holdings(
      mainCurrency: 'USD',
      asOf: LocalDate(2026, 10, 13),
    );

    expect(rows, hasLength(1));
    final row = rows.single;
    expect(row.holdingId, holdingId);
    expect(row.security.symbol, 'FLEXI');
    expect(row.security.currency, 'INR');
    expect(row.transactions, hasLength(1));
    expect(row.transactions.single.quantityDecimal, '10');
    expect(row.quote!.priceDecimal, '80.00');
    expect(row.fx!.baseCurrency, 'USD');
    expect(row.fx!.quoteCurrency, 'INR');
    expect(row.fx!.rateDecimal, '84.00');
    expect(row.fxHistory, hasLength(2));
    expect(row.fxHistory.first.date, '2026-01-02');
    expect(row.fxHistory.last.rateDecimal, '84.00');
  });

  test('a holding with no quote has a null quote', () async {
    final securityId = _id(nextId++);
    await run(
      investments.planCreateSecurity(
        id: securityId,
        symbol: 'NQ',
        exchange: 'US',
        name: 'No quote',
        currency: 'USD',
        type: 'stock',
        assetClass: 'stocks',
      ),
    );
    await run(
      investments.planCreateHolding(
        id: _id(nextId++),
        accountId: _account,
        securityId: securityId,
      ),
    );

    final rows = await portfolio.holdings(
      mainCurrency: 'USD',
      asOf: LocalDate(2026, 10, 13),
    );

    expect(rows.single.quote, isNull);
    expect(rows.single.fx, isNull);
  });

  test('the read finds a pair recorded in the reverse direction', () async {
    await seedHolding(symbol: 'FLEXI', currency: 'INR', price: '80.00');
    nowMs += 1000;
    await run(
      prices.planSaveFxRate(
        id: _id(nextId++),
        baseCurrency: 'INR',
        quoteCurrency: 'USD',
        date: '2026-10-13',
        rateDecimal: '0.0119047619',
      ),
    );

    final rows = await portfolio.holdings(
      mainCurrency: 'USD',
      asOf: LocalDate(2026, 10, 13),
    );

    expect(rows.single.fx!.baseCurrency, 'INR');
    expect(rows.single.fx!.quoteCurrency, 'USD');
  });

  test('a missing pair stays null for a foreign holding', () async {
    await seedHolding(symbol: 'FLEXI', currency: 'INR', price: '80.00');

    final rows = await portfolio.holdings(
      mainCurrency: 'USD',
      asOf: LocalDate(2026, 10, 13),
    );

    expect(rows.single.fx, isNull);
  });

  test('the quote uses the read date, not a later quote', () async {
    await seedHolding(symbol: 'VTI', currency: 'USD', price: '304.00');
    nowMs += 1000;
    final security = await portfolio.holdings(
      mainCurrency: 'USD',
      asOf: LocalDate(2026, 10, 12),
    );

    expect(security.single.quote, isNull);
  });
}
