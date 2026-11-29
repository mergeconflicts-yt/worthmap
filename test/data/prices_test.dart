// SPEC 4.1, 4.9, 12; DATABASE_DESIGN 4.5: manual quotes and FX observations.
//
// A manual quote and an FX observation are authored, immutable evidence: a
// correction adds a row that supersedes the old one. A read selects the newest
// row on or before the asked date. A missing row gives null (Missing), never a
// zero price or a rate of one.

import 'package:contour/core/dates.dart';
import 'package:contour/data/db/db.dart';
import 'package:contour/data/repositories/prices.dart';
import 'package:contour/data/repositories/write_plan.dart';
import 'package:flutter_test/flutter_test.dart';

String _id(int n) =>
    '00000000-0000-7000-8000-${n.toRadixString(16).padLeft(12, '0')}';

const String _receipt = '00000000-0000-7000-8000-0000000000f0';

void main() {
  late Vault vault;
  late CommandRepository commands;
  late PriceRepository prices;
  var nextId = 700;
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
    prices = PriceRepository(
      db: vault.database,
      clockUtc: () => DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true),
    );
    await vault.database.customStatement(
      "INSERT INTO currencies (code, minor_digits) VALUES ('USD', 2)",
    );
    await vault.database.customStatement(
      "INSERT INTO currencies (code, minor_digits) VALUES ('EUR', 2)",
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
      'INSERT INTO securities (id, created_at, updated_at, deleted_at, '
      'revision, symbol, exchange, name, currency, type, asset_class, '
      'public_instrument_id) '
      "VALUES ('00000000-0000-7000-8000-0000000000a0', ?, ?, NULL, 1, 'VTI', "
      "'US', 'Vanguard Total Stock Market ETF', 'USD', 'etf', 'equityEtfs', "
      'NULL)',
      [nowMs, nowMs],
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
      commandType: 'price.seed',
      draftId: _id(90 + nextId++),
      formType: 'price',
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

  Future<String> saveQuote(
    String date,
    String price, {
    String id = 'q1',
    String basis = 'unadjusted',
    String currency = 'USD',
  }) async {
    final quoteId = _id(nextId++);
    nowMs += 1000;
    await run(
      prices.planSaveManualQuote(
        id: quoteId,
        securityId: '00000000-0000-7000-8000-0000000000a0',
        date: date,
        priceDecimal: price,
        currency: currency,
        basis: basis,
      ),
    );
    return quoteId;
  }

  Future<void> saveFx(
    String date,
    String rate, {
    String base = 'USD',
    String quote = 'EUR',
  }) async {
    nowMs += 1000;
    await run(
      prices.planSaveFxRate(
        id: _id(nextId++),
        baseCurrency: base,
        quoteCurrency: quote,
        date: date,
        rateDecimal: rate,
      ),
    );
  }

  group('manual quotes', () {
    test('a saved quote round-trips with its exact price text', () async {
      final id = await saveQuote('2026-10-13', '104.50');

      final row = await prices.latestManualQuote(
        securityId: '00000000-0000-7000-8000-0000000000a0',
        asOf: LocalDate(2026, 10, 13),
      );

      expect(row, isNotNull);
      expect(row!.id, id);
      expect(row.priceDecimal, '104.50');
      expect(row.currency, 'USD');
      expect(row.basis, 'unadjusted');
      expect(row.source, 'manual');
    });

    test('the read uses the newest quote on or before the date', () async {
      await saveQuote('2026-10-02', '101.00');
      await saveQuote('2026-10-09', '103.00');
      await saveQuote('2026-10-14', '106.00');

      final row = await prices.latestManualQuote(
        securityId: '00000000-0000-7000-8000-0000000000a0',
        asOf: LocalDate(2026, 10, 13),
      );

      expect(row!.priceDecimal, '103.00');
      expect(row.date, '2026-10-09');
    });

    test('a later quote is not used for an earlier date', () async {
      await saveQuote('2026-10-14', '106.00');

      final row = await prices.latestManualQuote(
        securityId: '00000000-0000-7000-8000-0000000000a0',
        asOf: LocalDate(2026, 10, 13),
      );

      expect(row, isNull);
    });

    test('a correction on the same date wins and the old row stays', () async {
      await saveQuote('2026-10-13', '104.50');
      await saveQuote('2026-10-13', '104.75');

      final row = await prices.latestManualQuote(
        securityId: '00000000-0000-7000-8000-0000000000a0',
        asOf: LocalDate(2026, 10, 13),
      );
      final history = await prices.manualQuotesFor(
        securityId: '00000000-0000-7000-8000-0000000000a0',
      );

      expect(row!.priceDecimal, '104.75');
      expect(
        <String>[for (final q in history) q.priceDecimal],
        <String>['104.50', '104.75'],
      );
    });

    test('the basis separates two series for one security', () async {
      await saveQuote('2026-10-13', '104.50');
      await saveQuote('2026-10-13', '102.10', basis: 'totalReturn');

      final plain = await prices.latestManualQuote(
        securityId: '00000000-0000-7000-8000-0000000000a0',
        asOf: LocalDate(2026, 10, 13),
      );
      final total = await prices.latestManualQuote(
        securityId: '00000000-0000-7000-8000-0000000000a0',
        asOf: LocalDate(2026, 10, 13),
        basis: 'totalReturn',
      );

      expect(plain!.priceDecimal, '104.50');
      expect(total!.priceDecimal, '102.10');
    });

    test('a zero or negative price is rejected', () async {
      expect(
        () => prices.planSaveManualQuote(
          id: _id(nextId++),
          securityId: '00000000-0000-7000-8000-0000000000a0',
          date: '2026-10-13',
          priceDecimal: '0',
          currency: 'USD',
        ),
        throwsArgumentError,
      );
      expect(
        () => prices.planSaveManualQuote(
          id: _id(nextId++),
          securityId: '00000000-0000-7000-8000-0000000000a0',
          date: '2026-10-13',
          priceDecimal: '-1.20',
          currency: 'USD',
        ),
        throwsArgumentError,
      );
    });
  });

  group('FX observations', () {
    test('a saved rate round-trips in its pair', () async {
      await saveFx('2026-10-13', '1.05');

      final row = await prices.latestFx(
        baseCurrency: 'USD',
        quoteCurrency: 'EUR',
        asOf: LocalDate(2026, 10, 13),
      );

      expect(row, isNotNull);
      expect(row!.rateDecimal, '1.05');
      expect(row.baseCurrency, 'USD');
      expect(row.quoteCurrency, 'EUR');
      expect(row.source, 'manual');
    });

    test('the read uses the nearest earlier rate', () async {
      await saveFx('2026-10-02', '1.04');
      await saveFx('2026-10-09', '1.05');

      final row = await prices.latestFx(
        baseCurrency: 'USD',
        quoteCurrency: 'EUR',
        asOf: LocalDate(2026, 10, 13),
      );

      expect(row!.rateDecimal, '1.05');
      expect(row.date, '2026-10-09');
    });

    test('a pair with no rate gives null, not one', () async {
      final row = await prices.latestFx(
        baseCurrency: 'USD',
        quoteCurrency: 'INR',
        asOf: LocalDate(2026, 10, 13),
      );

      expect(row, isNull);
    });

    test('a rate is not used in reverse for its mirror pair', () async {
      await saveFx('2026-10-13', '1.05');

      final row = await prices.latestFx(
        baseCurrency: 'EUR',
        quoteCurrency: 'USD',
        asOf: LocalDate(2026, 10, 13),
      );

      expect(row, isNull);
    });

    test('a zero or negative rate is rejected', () async {
      expect(
        () => prices.planSaveFxRate(
          id: _id(nextId++),
          baseCurrency: 'USD',
          quoteCurrency: 'EUR',
          date: '2026-10-13',
          rateDecimal: '0',
        ),
        throwsArgumentError,
      );
      expect(
        () => prices.planSaveFxRate(
          id: _id(nextId++),
          baseCurrency: 'USD',
          quoteCurrency: 'EUR',
          date: '2026-10-13',
          rateDecimal: '0.000',
        ),
        throwsArgumentError,
      );
    });

    test('a pair with the same currency on both sides is rejected', () async {
      expect(
        () => prices.planSaveFxRate(
          id: _id(nextId++),
          baseCurrency: 'USD',
          quoteCurrency: 'USD',
          date: '2026-10-13',
          rateDecimal: '1',
        ),
        throwsArgumentError,
      );
    });
  });
}
