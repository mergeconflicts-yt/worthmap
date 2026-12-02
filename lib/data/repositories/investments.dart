// SPEC 9.4; DATABASE_DESIGN 4.4–4.6; DECISIONS `CLOSED-G03`: investment reads
// and prepared writes.
//
// Reads only the authored rows: a security, a holding (account + security), its
// investment transactions and its position observations. A holding is the one
// link between an account and a security, so a transaction names no account of
// its own. A position observation never carries cost and a repeated source
// identity writes no second row.
//
// Quantity and price stay exact `Decimal` text; money stays integer minor
// units. No formatting and no logs (AGENTS 2.6).
library;

import 'dart:convert';

import 'package:decimal/decimal.dart';
import 'package:drift/drift.dart';

import '../db/app_database.dart';
import '../db/command_repository.dart';
import 'write_plan.dart';

/// SPEC 9.4: one security.
final class SecurityRow {
  const SecurityRow({
    required this.id,
    required this.symbol,
    required this.exchange,
    required this.name,
    required this.currency,
    required this.type,
    required this.assetClass,
    this.sector,
  });

  final String id;
  final String symbol;

  /// The listing venue. The schema requires one (1 to 64 characters).
  final String exchange;
  final String name;
  final String currency;
  final String type;
  final String assetClass;

  /// SPEC 6.7: the recorded sector, or null when it is not recorded. A fund
  /// is not split into the sectors inside it.
  final String? sector;
}

/// One holding: the link between an account and a security.
final class HoldingRow {
  const HoldingRow({
    required this.id,
    required this.accountId,
    required this.securityId,
    required this.costMethod,
  });

  final String id;
  final String accountId;
  final String securityId;

  /// `average` in v1; a per-account FIFO election comes later.
  final String costMethod;
}

/// One authored investment transaction.
final class InvestmentTransactionRow {
  const InvestmentTransactionRow({
    required this.id,
    required this.holdingId,
    required this.date,
    required this.type,
    required this.quantityDecimal,
    required this.currency,
    this.priceDecimal,
    this.amountMinor,
    this.feeMinor,
    this.taxMinor,
    this.source = 'manual',
  });

  final String id;
  final String holdingId;
  final String date;
  final String type;

  /// The share quantity as exact text.
  final String quantityDecimal;

  /// The price per share as exact text, or null.
  final String? priceDecimal;
  final int? amountMinor;
  final int? feeMinor;
  final int? taxMinor;
  final String currency;
  final String source;
}

/// One recorded position checkpoint.
final class PositionObservationRow {
  const PositionObservationRow({
    required this.id,
    required this.holdingId,
    required this.date,
    required this.currency,
    required this.valueState,
    required this.quantityDecimal,
    this.valueMinor,
    this.source = 'manual',
    this.sourceIdentityId,
  });

  final String id;
  final String holdingId;
  final String date;

  /// The shares seen. The schema requires a quantity on every checkpoint.
  final String quantityDecimal;
  final int? valueMinor;
  final String currency;

  /// `known`, `estimated` or `missing`.
  final String valueState;
  final String source;

  /// The `source_identities` row that produced the checkpoint, or null.
  final int? sourceIdentityId;
}

/// Investment reads and prepared writes.
final class InvestmentRepository {
  InvestmentRepository({
    required AppDatabase db,
    required DateTime Function() clockUtc,
  })  : _db = db,
        _clockUtc = clockUtc;

  final AppDatabase _db;
  final DateTime Function() _clockUtc;

  int _nowMs() => _clockUtc().millisecondsSinceEpoch;

  /// Every live security by symbol.
  Future<List<SecurityRow>> listSecurities() async {
    final rows = await _db
        .customSelect(
          'SELECT id, symbol, exchange, name, currency, type, asset_class, '
          'sector '
          'FROM securities WHERE deleted_at IS NULL ORDER BY symbol',
        )
        .get();
    return <SecurityRow>[
      for (final row in rows)
        SecurityRow(
          id: row.data['id'] as String,
          symbol: row.data['symbol'] as String,
          exchange: row.data['exchange'] as String,
          name: row.data['name'] as String,
          currency: row.data['currency'] as String,
          type: row.data['type'] as String,
          assetClass: row.data['asset_class'] as String,
          sector: row.data['sector'] as String?,
        ),
    ];
  }

  /// One security, or null when it is absent or deleted.
  Future<SecurityRow?> securityById(String id) async {
    final row = await _db.customSelect(
      'SELECT id, symbol, exchange, name, currency, type, asset_class, '
      'sector '
      'FROM securities WHERE id = ? AND deleted_at IS NULL',
      variables: <Variable<Object>>[Variable(id)],
    ).getSingleOrNull();
    if (row == null) {
      return null;
    }
    return SecurityRow(
      id: row.data['id'] as String,
      symbol: row.data['symbol'] as String,
      exchange: row.data['exchange'] as String,
      name: row.data['name'] as String,
      currency: row.data['currency'] as String,
      type: row.data['type'] as String,
      assetClass: row.data['asset_class'] as String,
      sector: row.data['sector'] as String?,
    );
  }

  /// The holdings of one account, by security symbol.
  Future<List<HoldingRow>> holdingsForAccount(String accountId) async {
    final rows = await _db.customSelect(
      'SELECT h.id, h.account_id, h.security_id, h.cost_method '
      'FROM holdings h JOIN securities s ON s.id = h.security_id '
      'WHERE h.account_id = ? AND h.deleted_at IS NULL '
      'AND s.deleted_at IS NULL ORDER BY s.symbol',
      variables: <Variable<Object>>[Variable(accountId)],
    ).get();
    return <HoldingRow>[
      for (final row in rows)
        HoldingRow(
          id: row.data['id'] as String,
          accountId: row.data['account_id'] as String,
          securityId: row.data['security_id'] as String,
          costMethod: row.data['cost_method'] as String,
        ),
    ];
  }

  /// One holding for an account and a security, or null.
  Future<HoldingRow?> holdingFor({
    required String accountId,
    required String securityId,
  }) async {
    final row = await _db.customSelect(
      'SELECT id, account_id, security_id, cost_method FROM holdings '
      'WHERE account_id = ? AND security_id = ? AND deleted_at IS NULL',
      variables: <Variable<Object>>[
        Variable(accountId),
        Variable(securityId),
      ],
    ).getSingleOrNull();
    if (row == null) {
      return null;
    }
    return HoldingRow(
      id: row.data['id'] as String,
      accountId: row.data['account_id'] as String,
      securityId: row.data['security_id'] as String,
      costMethod: row.data['cost_method'] as String,
    );
  }

  /// One holding's transactions, oldest first.
  Future<List<InvestmentTransactionRow>> transactionsForHolding(
    String holdingId,
  ) async {
    final rows = await _db.customSelect(
      'SELECT id, holding_id, date, type, quantity_decimal, price_decimal, '
      'amount_minor, fee_minor, tax_minor, currency, source '
      'FROM investment_transactions WHERE holding_id = ? '
      'AND deleted_at IS NULL ORDER BY date, created_at',
      variables: <Variable<Object>>[Variable(holdingId)],
    ).get();
    return <InvestmentTransactionRow>[
      for (final row in rows)
        InvestmentTransactionRow(
          id: row.data['id'] as String,
          holdingId: row.data['holding_id'] as String,
          date: row.data['date'] as String,
          type: row.data['type'] as String,
          quantityDecimal: row.data['quantity_decimal'] as String,
          priceDecimal: row.data['price_decimal'] as String?,
          amountMinor: row.data['amount_minor'] as int?,
          feeMinor: row.data['fee_minor'] as int?,
          taxMinor: row.data['tax_minor'] as int?,
          currency: row.data['currency'] as String,
          source: row.data['source'] as String,
        ),
    ];
  }

  /// One holding's observations, oldest first.
  Future<List<PositionObservationRow>> observationsForHolding(
    String holdingId,
  ) async {
    final rows = await _db.customSelect(
      'SELECT id, holding_id, date, quantity_decimal, value_minor, currency, '
      'value_state, source, source_identity_id FROM position_observations '
      'WHERE holding_id = ? AND deleted_at IS NULL ORDER BY date, created_at',
      variables: <Variable<Object>>[Variable(holdingId)],
    ).get();
    return <PositionObservationRow>[
      for (final row in rows)
        PositionObservationRow(
          id: row.data['id'] as String,
          holdingId: row.data['holding_id'] as String,
          date: row.data['date'] as String,
          quantityDecimal: row.data['quantity_decimal'] as String,
          valueMinor: row.data['value_minor'] as int?,
          currency: row.data['currency'] as String,
          valueState: row.data['value_state'] as String,
          source: row.data['source'] as String,
          sourceIdentityId: row.data['source_identity_id'] as int?,
        ),
    ];
  }

  /// True when the source identity already wrote a checkpoint for the holding.
  Future<bool> observationExists({
    required String holdingId,
    required int sourceIdentityId,
  }) async {
    final row = await _db.customSelect(
      'SELECT 1 AS found FROM position_observations '
      'WHERE holding_id = ? AND source_identity_id = ? AND deleted_at IS NULL',
      variables: <Variable<Object>>[
        Variable(holdingId),
        Variable(sourceIdentityId),
      ],
    ).getSingleOrNull();
    return row != null;
  }

  /// One security (one authored row).
  WritePlan planCreateSecurity({
    required String id,
    required String symbol,
    required String exchange,
    required String name,
    required String currency,
    required String type,
    required String assetClass,
    String? sector,
  }) {
    final now = _nowMs();
    return WritePlan(
      changes: <ChangeLogEntry>[
        ChangeLogEntry(
          entityId: id,
          toRevision: 1,
          changeKind: 'create',
          afterJson: jsonEncode(<String, Object?>{'symbol': symbol}),
          schemaVersion: 1,
        ),
      ],
      apply: () async {
        await _db.customStatement(
          'INSERT INTO securities (id, created_at, updated_at, deleted_at, '
          'revision, symbol, exchange, name, currency, type, asset_class, '
          'public_instrument_id, sector) VALUES (?, ?, ?, NULL, 1, ?, ?, ?, '
          '?, ?, ?, NULL, ?)',
          [
            id,
            now,
            now,
            symbol,
            exchange,
            name,
            currency,
            type,
            assetClass,
            sector,
          ],
        );
      },
    );
  }

  /// One holding: the account and the security, with the average-cost method.
  WritePlan planCreateHolding({
    required String id,
    required String accountId,
    required String securityId,
    String costMethod = 'average',
  }) {
    if (costMethod != 'average' && costMethod != 'fifo') {
      throw ArgumentError.value(costMethod, 'costMethod', 'Unknown method');
    }
    final now = _nowMs();
    return WritePlan(
      changes: <ChangeLogEntry>[
        ChangeLogEntry(
          entityId: id,
          toRevision: 1,
          changeKind: 'create',
          afterJson: jsonEncode(<String, Object?>{
            'accountId': accountId,
            'securityId': securityId,
          }),
          schemaVersion: 1,
        ),
      ],
      apply: () async {
        await _db.customStatement(
          'INSERT INTO holdings (id, created_at, updated_at, deleted_at, '
          'revision, account_id, security_id, cost_method) '
          'VALUES (?, ?, ?, NULL, 1, ?, ?, ?)',
          [id, now, now, accountId, securityId, costMethod],
        );
      },
    );
  }

  /// One authored investment transaction inside its holding.
  WritePlan planSaveTransaction({
    required String id,
    required String holdingId,
    required String eventId,
    required String date,
    required String type,
    required String quantityDecimal,
    required String currency,
    String? priceDecimal,
    int? amountMinor,
    int? feeMinor,
    int? taxMinor,
    String source = 'manual',
  }) {
    final decoded = double.tryParse(quantityDecimal);
    if (decoded == null && quantityDecimal.trim() != '0') {
      throw ArgumentError.value(
        quantityDecimal,
        'quantityDecimal',
        'Must be a decimal text',
      );
    }
    final now = _nowMs();
    return WritePlan(
      changes: <ChangeLogEntry>[
        ChangeLogEntry(
          entityId: id,
          toRevision: 1,
          changeKind: 'create',
          afterJson: jsonEncode(<String, Object?>{
            'holdingId': holdingId,
            'type': type,
          }),
          schemaVersion: 1,
        ),
      ],
      apply: () async {
        await _db.customStatement(
          'INSERT INTO investment_transactions (id, created_at, updated_at, '
          'deleted_at, revision, event_id, holding_id, date, type, '
          'effective_at, order_sequence, order_scope, order_source, '
          'quantity_decimal, price_decimal, amount_minor, fee_minor, '
          'tax_minor, currency, source) '
          "VALUES (?, ?, ?, NULL, 1, ?, ?, ?, ?, NULL, NULL, NULL, 'unknown', "
          '?, ?, ?, ?, ?, ?, ?)',
          [
            id,
            now,
            now,
            eventId,
            holdingId,
            date,
            type,
            quantityDecimal,
            priceDecimal,
            amountMinor,
            feeMinor,
            taxMinor,
            currency,
            source,
          ],
        );
      },
    );
  }

  /// One recorded event from C04 (SPEC 9.4; DECISIONS `C04-SCOPE`): the
  /// financial event, its one cash posting, the investment transaction and,
  /// for a first buy, the holding.
  ///
  /// All rows land in one command (AGENTS 6.5). The cash posting carries the
  /// sign: a buy takes cash out of the account, a sell and a dividend add it.
  /// A holding is the link between the account and the security, so the
  /// investment row names the holding and no account.
  ///
  /// [cashKind] is `transfer` for a buy, `saleProceeds` for a sell and
  /// `income` for a dividend: those words keep the event out of the spending
  /// totals, or put it in money in, as its kind requires.
  WritePlan planRecordEvent({
    required String eventId,
    required String cashId,
    required String investmentTransactionId,
    required String holdingId,
    required String accountId,
    required String securityId,
    required String date,
    required String type,
    required String currency,
    required int cashMinor,
    required String cashKind,
    String? quantityDecimal,
    String? priceDecimal,
    int? amountMinor,
    int? feeMinor,
    int? taxMinor,
    String eventType = 'investment',
    String source = 'manual',
    bool createsHolding = false,
  }) {
    if (type != 'buy' && type != 'sell' && type != 'dividend') {
      throw ArgumentError.value(type, 'type', 'Unknown event type');
    }
    if (cashKind != 'transfer' &&
        cashKind != 'saleProceeds' &&
        cashKind != 'income') {
      throw ArgumentError.value(cashKind, 'cashKind', 'Unknown cash kind');
    }
    if (cashKind == 'transfer' && cashMinor > 0) {
      throw ArgumentError.value(
        cashMinor,
        'cashMinor',
        'A buy takes cash out of the account',
      );
    }
    if (cashKind != 'transfer' && cashMinor < 0) {
      throw ArgumentError.value(
        cashMinor,
        'cashMinor',
        'A sell or a dividend adds cash to the account',
      );
    }
    if (type == 'dividend') {
      if (quantityDecimal != null) {
        throw ArgumentError.value(
          quantityDecimal,
          'quantityDecimal',
          'A dividend moves no shares',
        );
      }
    } else if (quantityDecimal == null ||
        Decimal.tryParse(quantityDecimal) == null) {
      throw ArgumentError.value(
        quantityDecimal,
        'quantityDecimal',
        'A share event needs a decimal quantity',
      );
    }
    if (priceDecimal != null && Decimal.tryParse(priceDecimal) == null) {
      throw ArgumentError.value(
        priceDecimal,
        'priceDecimal',
        'Must be a decimal text',
      );
    }
    final now = _nowMs();
    return WritePlan(
      changes: <ChangeLogEntry>[
        ChangeLogEntry(
          entityId: eventId,
          toRevision: 1,
          changeKind: 'create',
          afterJson: jsonEncode(<String, Object?>{
            'eventType': eventType,
            'date': date,
          }),
          schemaVersion: 1,
        ),
        if (createsHolding)
          ChangeLogEntry(
            entityId: holdingId,
            toRevision: 1,
            changeKind: 'create',
            afterJson: jsonEncode(<String, Object?>{
              'accountId': accountId,
              'securityId': securityId,
            }),
            schemaVersion: 1,
          ),
        ChangeLogEntry(
          entityId: investmentTransactionId,
          toRevision: 1,
          changeKind: 'create',
          afterJson: jsonEncode(<String, Object?>{
            'holdingId': holdingId,
            'type': type,
            'cashMinor': cashMinor,
          }),
          schemaVersion: 1,
        ),
        ChangeLogEntry(
          entityId: cashId,
          toRevision: 1,
          changeKind: 'create',
          afterJson: jsonEncode(<String, Object?>{
            'amountMinor': cashMinor,
            'currency': currency,
            'kind': cashKind,
          }),
          schemaVersion: 1,
        ),
      ],
      apply: () async {
        // The single writer runs one command at a time; the event carries
        // that operation id (financial_events.operation_id).
        final intent = await _db.customSelect(
          'SELECT operation_id FROM operation_intents WHERE state = ? LIMIT 1',
          variables: [const Variable('running')],
        ).getSingleOrNull();
        if (intent == null) {
          throw StateError('No running operation for the event');
        }
        final operationId = intent.data['operation_id'] as String;
        await _db.customStatement(
          'INSERT INTO financial_events (id, created_at, updated_at, '
          'deleted_at, revision, event_type, date, operation_id, '
          'supersedes_event_id) VALUES (?, ?, ?, NULL, 1, ?, ?, ?, NULL)',
          [eventId, now, now, eventType, date, operationId],
        );
        if (createsHolding) {
          await _db.customStatement(
            'INSERT INTO holdings (id, created_at, updated_at, deleted_at, '
            'revision, account_id, security_id, cost_method) '
            "VALUES (?, ?, ?, NULL, 1, ?, ?, 'average')",
            [holdingId, now, now, accountId, securityId],
          );
        }
        await _db.customStatement(
          'INSERT INTO investment_transactions (id, created_at, updated_at, '
          'deleted_at, revision, event_id, holding_id, date, type, '
          'effective_at, order_sequence, order_scope, order_source, '
          'quantity_decimal, price_decimal, amount_minor, fee_minor, '
          'tax_minor, currency, source) '
          "VALUES (?, ?, ?, NULL, 1, ?, ?, ?, ?, NULL, NULL, NULL, 'unknown', "
          '?, ?, ?, ?, ?, ?, ?)',
          [
            investmentTransactionId,
            now,
            now,
            eventId,
            holdingId,
            date,
            type,
            quantityDecimal,
            priceDecimal,
            amountMinor,
            feeMinor,
            taxMinor,
            currency,
            source,
          ],
        );
        await _db.customStatement(
          'INSERT INTO transactions (id, created_at, updated_at, deleted_at, '
          'revision, event_id, account_id, date, amount_minor, currency, '
          'kind, merchant_name, note, category_id, source, is_estimated) '
          'VALUES (?, ?, ?, NULL, 1, ?, ?, ?, ?, ?, ?, NULL, NULL, NULL, ?, 0)',
          [
            cashId,
            now,
            now,
            eventId,
            accountId,
            date,
            cashMinor,
            currency,
            cashKind,
            source,
          ],
        );
        await _bumpAccountRevision(accountId);
      },
    );
  }

  Future<void> _bumpAccountRevision(String accountId) async {
    await _db.customStatement(
      'INSERT INTO dependency_scopes (kind, scope_key) '
      'SELECT ?, ? WHERE NOT EXISTS ('
      'SELECT 1 FROM dependency_scopes WHERE kind = ? AND scope_key = ?)',
      ['account', accountId, 'account', accountId],
    );
    await _db.customStatement(
      'UPDATE dependency_revisions SET revision = revision + 1 '
      'WHERE scope_id = (SELECT id FROM dependency_scopes '
      'WHERE kind = ? AND scope_key = ?)',
      ['account', accountId],
    );
    await _db.customStatement(
      'INSERT INTO dependency_revisions (scope_id, revision) '
      'SELECT id, 1 FROM dependency_scopes WHERE kind = ? AND scope_key = ? '
      'AND NOT EXISTS (SELECT 1 FROM dependency_revisions '
      'WHERE scope_id = dependency_scopes.id)',
      ['account', accountId],
    );
  }

  /// One position checkpoint. The row carries no cost: a checkpoint cannot
  /// invent cost basis.
  ///
  /// F12-A, F12-B: the caller checks [observationExists] for the source
  /// identity and prepares no write when it is true, so a repeated screenshot
  /// or import adds neither a row nor a ChangeLog entry.
  WritePlan planSaveObservation({
    required String id,
    required String holdingId,
    required String date,
    required String currency,
    required String quantityDecimal,
    int? valueMinor,
    String valueState = 'known',
    String source = 'manual',
    int? sourceIdentityId,
  }) {
    if (valueState != 'known' &&
        valueState != 'estimated' &&
        valueState != 'missing') {
      throw ArgumentError.value(valueState, 'valueState', 'Unknown state');
    }
    if (valueState == 'missing' && valueMinor != null) {
      throw ArgumentError('A missing checkpoint has no value');
    }
    if (valueState != 'missing' && valueMinor == null) {
      throw ArgumentError('A known or estimated checkpoint needs a value');
    }
    final now = _nowMs();
    return WritePlan(
      changes: <ChangeLogEntry>[
        ChangeLogEntry(
          entityId: id,
          toRevision: 1,
          changeKind: 'create',
          afterJson: jsonEncode(<String, Object?>{
            'holdingId': holdingId,
            'valueState': valueState,
          }),
          schemaVersion: 1,
        ),
      ],
      apply: () async {
        await _db.customStatement(
          'INSERT INTO position_observations (id, created_at, updated_at, '
          'deleted_at, revision, holding_id, date, quantity_decimal, '
          'value_minor, currency, value_state, source, source_identity_id, '
          'supersedes_observation_id) '
          'VALUES (?, ?, ?, NULL, 1, ?, ?, ?, ?, ?, ?, ?, ?, NULL)',
          [
            id,
            now,
            now,
            holdingId,
            date,
            quantityDecimal,
            valueMinor,
            currency,
            valueState,
            source,
            sourceIdentityId,
          ],
        );
      },
    );
  }
}
