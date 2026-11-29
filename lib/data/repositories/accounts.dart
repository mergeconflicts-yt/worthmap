// P14 (DECISIONS CLOSED-G01; DATABASE_DESIGN 4.1): accounts, anchors and
// balances.
//
// G01-A: an anchor is the balance at the end of its local date, inclusive.
// G01-B: balance = anchor + accepted postings strictly after the anchor date.
// G01-E: no selected anchor is Missing, never zero; an entered zero is real.
// The stored balance is signed (a liability is negative); the screen shows an
// owed amount as its positive value.

import 'dart:convert';

import 'package:decimal/decimal.dart';
import 'package:drift/drift.dart';

import '../../core/money.dart';
import '../db/app_database.dart';
import '../db/command_repository.dart';
import 'write_plan.dart';

/// One account row.
final class AccountRow {
  const AccountRow({
    required this.id,
    required this.name,
    required this.type,
    required this.currency,
    required this.isLiability,
    required this.isLiquid,
    required this.includeInNetWorth,
    required this.revision,
    this.institution,
  });

  final String id;
  final String name;
  final String type;
  final String currency;
  final bool isLiability;
  final bool isLiquid;
  final bool includeInNetWorth;
  final int revision;

  /// SPEC 9.2: the bank or broker name. Null when the user entered none.
  final String? institution;
}

/// SPEC 6.6, X41: one account and its value at the read date.
final class AccountDetail {
  const AccountDetail({required this.account, required this.balance});

  final AccountRow account;

  /// Known from the selected anchor, or Missing (G01-E).
  final AccountBalance balance;
}

/// SPEC 9.2, schema version 10: one value method per account.
///
/// The rule holds the method and its bounded parameters. The real value stays
/// the selected balance anchor, so this row holds no balance.
final class ValuationRuleRow {
  const ValuationRuleRow({
    required this.id,
    required this.accountId,
    required this.method,
    required this.parametersJson,
    required this.revision,
  });

  final String id;
  final String accountId;
  final String method;
  final String parametersJson;
  final int revision;
}

/// SPEC 9.2: the value methods. The database check holds the same list.
const Set<String> kValueMethods = <String>{
  'marketPrice',
  'interest',
  'contribution',
  'weightPrice',
  'manual',
  'depreciation',
  'capitalAccount',
};

/// SPEC 9.2, schema version 10: card metadata on one account.
final class CardDetailsRow {
  const CardDetailsRow({
    required this.id,
    required this.accountId,
    required this.creditLimitMinor,
    required this.statementDay,
    required this.dueDay,
    required this.minimumRuleJson,
    required this.revision,
    this.payingAccountId,
    this.annualFeeMinor,
    this.annualFeeDate,
  });

  final String id;
  final String accountId;
  final int creditLimitMinor;
  final int statementDay;
  final int dueDay;

  /// DECISIONS `P4-CARD-MINIMUM-RULE`: the minimum comes from each statement.
  final String minimumRuleJson;
  final String? payingAccountId;
  final int? annualFeeMinor;
  final String? annualFeeDate;
  final int revision;
}

/// SPEC 9.2, schema version 10: loan metadata on one account.
final class LoanDetailsRow {
  const LoanDetailsRow({
    required this.id,
    required this.accountId,
    required this.originalMinor,
    required this.rateDecimal,
    required this.rateType,
    required this.emiMinor,
    required this.emiDay,
    required this.revision,
    this.nextResetDate,
    this.endDate,
    this.prepaymentRule,
    this.payingAccountId,
    this.linkedAssetId,
  });

  final String id;
  final String accountId;
  final int originalMinor;
  final String rateDecimal;
  final String rateType;
  final String? nextResetDate;
  final int emiMinor;
  final int emiDay;
  final String? endDate;
  final String? prepaymentRule;
  final String? payingAccountId;
  final String? linkedAssetId;
  final int revision;
}

/// One recorded balance at a local date (X41 "Last 30 days").
final class BalancePoint {
  const BalancePoint({required this.date, required this.amountMinor});

  final String date;
  final int amountMinor;
}

/// The selected balance anchor of one account.
final class AnchorRow {
  const AnchorRow({
    required this.id,
    required this.date,
    required this.balanceMinor,
    required this.currency,
  });

  final String id;
  final String date;
  final int balanceMinor;
  final String currency;
}

/// G01-E: a balance is known from a selected anchor, or Missing.
sealed class AccountBalance {
  const AccountBalance();
}

/// The balance at the cut-off, from the selected anchor plus later postings.
final class KnownBalance extends AccountBalance {
  const KnownBalance({required this.amount, required this.anchorDate});

  final Money amount;
  final String anchorDate;
}

/// No selected anchor: Missing (never zero).
final class MissingBalance extends AccountBalance {
  const MissingBalance();
}

/// X46, X48: one card statement (immutable evidence).
final class CardStatementRow {
  const CardStatementRow({
    required this.id,
    required this.accountId,
    required this.closeDate,
    required this.dueDate,
    required this.fullAmountMinor,
    required this.minimumMinor,
    required this.currency,
  });

  final String id;
  final String accountId;
  final String closeDate;
  final String dueDate;
  final int fullAmountMinor;
  final int minimumMinor;
  final String currency;
}

/// Account reads and prepared writes.
final class AccountRepository {
  AccountRepository({
    required AppDatabase db,
    required DateTime Function() clockUtc,
  })  : _db = db,
        _clockUtc = clockUtc;

  final AppDatabase _db;
  final DateTime Function() _clockUtc;

  int _nowMs() => _clockUtc().millisecondsSinceEpoch;

  /// Accounts by name.
  Future<List<AccountRow>> list() async {
    final rows = await _db
        .customSelect(
          'SELECT id, name, type, currency, institution, is_liability, '
          'is_liquid, include_in_net_worth, revision FROM accounts '
          'WHERE deleted_at IS NULL ORDER BY name',
        )
        .get();
    return <AccountRow>[
      for (final row in rows)
        AccountRow(
          id: row.data['id'] as String,
          name: row.data['name'] as String,
          type: row.data['type'] as String,
          currency: row.data['currency'] as String,
          isLiability: (row.data['is_liability'] as int) == 1,
          isLiquid: (row.data['is_liquid'] as int) == 1,
          includeInNetWorth: (row.data['include_in_net_worth'] as int) == 1,
          revision: row.data['revision'] as int,
          institution: row.data['institution'] as String?,
        ),
    ];
  }

  /// X41: one live account and its value at [asOf]. Null when it is absent.
  Future<AccountDetail?> findById({
    required String id,
    required String asOf,
  }) async {
    final row = await _db.customSelect(
      'SELECT id, name, type, currency, institution, is_liability, '
      'is_liquid, include_in_net_worth, revision FROM accounts '
      'WHERE id = ? AND deleted_at IS NULL',
      variables: [Variable(id)],
    ).getSingleOrNull();
    if (row == null) {
      return null;
    }
    final account = AccountRow(
      id: row.data['id'] as String,
      name: row.data['name'] as String,
      type: row.data['type'] as String,
      currency: row.data['currency'] as String,
      isLiability: (row.data['is_liability'] as int) == 1,
      isLiquid: (row.data['is_liquid'] as int) == 1,
      includeInNetWorth: (row.data['include_in_net_worth'] as int) == 1,
      revision: row.data['revision'] as int,
      institution: row.data['institution'] as String?,
    );
    return AccountDetail(
      account: account,
      balance: await balanceAt(accountId: id, asOf: asOf),
    );
  }

  /// The selected anchor of [accountId], or null when none is set.
  Future<AnchorRow?> currentAnchor(String accountId) async {
    final row = await _db.customSelect(
      'SELECT a.id, a.date, a.balance_minor, a.currency '
      'FROM current_balance_anchors c '
      'JOIN balance_anchors a ON a.id = c.anchor_id '
      'WHERE c.account_id = ?',
      variables: [Variable(accountId)],
    ).getSingleOrNull();
    if (row == null) {
      return null;
    }
    return AnchorRow(
      id: row.data['id'] as String,
      date: row.data['date'] as String,
      balanceMinor: row.data['balance_minor'] as int,
      currency: row.data['currency'] as String,
    );
  }

  /// X41f: the anchor recorded on [date] (the term start), or null.
  Future<AnchorRow?> anchorOn({
    required String accountId,
    required String date,
  }) async {
    final row = await _db.customSelect(
      'SELECT id, date, balance_minor, currency FROM balance_anchors '
      'WHERE account_id = ? AND date = ? AND deleted_at IS NULL '
      'ORDER BY created_at LIMIT 1',
      variables: [Variable(accountId), Variable(date)],
    ).getSingleOrNull();
    if (row == null) {
      return null;
    }
    return AnchorRow(
      id: row.data['id'] as String,
      date: row.data['date'] as String,
      balanceMinor: row.data['balance_minor'] as int,
      currency: row.data['currency'] as String,
    );
  }

  /// X41: the recorded balance points of one account between [from] and [to].
  ///
  /// A point exists only for the selected anchor date, a date with a posting,
  /// and the read date. A day without a record has no point, never zero.
  Future<List<BalancePoint>> valueSeries({
    required String accountId,
    required String from,
    required String to,
  }) async {
    final anchor = await currentAnchor(accountId);
    if (anchor == null || to.compareTo(anchor.date) < 0) {
      return const <BalancePoint>[];
    }
    final rows = await _db.customSelect(
      'SELECT date, SUM(amount_minor) AS delta FROM transactions '
      'WHERE account_id = ? AND deleted_at IS NULL '
      'AND date > ? AND date <= ? '
      'GROUP BY date ORDER BY date',
      variables: [Variable(accountId), Variable(anchor.date), Variable(to)],
    ).get();
    final points = <BalancePoint>[];
    var running = anchor.balanceMinor;
    if (anchor.date.compareTo(from) >= 0) {
      points.add(BalancePoint(date: anchor.date, amountMinor: running));
    }
    for (final row in rows) {
      final date = row.data['date'] as String;
      running += row.data['delta'] as int;
      if (date.compareTo(from) < 0) {
        continue;
      }
      points.add(BalancePoint(date: date, amountMinor: running));
    }
    final last = points.isEmpty ? null : points.last;
    if (last == null || last.date != to) {
      final todayBalance = await balanceAt(accountId: accountId, asOf: to);
      if (todayBalance is KnownBalance) {
        points.add(
          BalancePoint(date: to, amountMinor: todayBalance.amount.minor),
        );
      }
    }
    return points;
  }

  /// X41: the two switches. They change aggregates only (F10 step 5).
  WritePlan planUpdateFlags({
    required String accountId,
    required int currentRevision,
    required bool countsAsCash,
    required bool includeInNetWorth,
  }) {
    final now = _nowMs();
    return WritePlan(
      changes: <ChangeLogEntry>[
        ChangeLogEntry(
          entityId: accountId,
          fromRevision: currentRevision,
          toRevision: currentRevision + 1,
          changeKind: 'edit',
          afterJson: jsonEncode(<String, Object?>{
            'isLiquid': countsAsCash,
            'includeInNetWorth': includeInNetWorth,
          }),
          schemaVersion: 1,
        ),
      ],
      apply: () async {
        await _db.customStatement(
          'UPDATE accounts SET is_liquid = ?, include_in_net_worth = ?, '
          'updated_at = ?, revision = revision + 1 WHERE id = ?',
          [countsAsCash ? 1 : 0, includeInNetWorth ? 1 : 0, now, accountId],
        );
      },
    );
  }

  /// G01-A to G01-E: the balance as at [asOf], or Missing.
  Future<AccountBalance> balanceAt({
    required String accountId,
    required String asOf,
  }) async {
    final pointer = await _db.customSelect(
      'SELECT a.date AS anchor_date, a.balance_minor, a.currency '
      'FROM current_balance_anchors c '
      'JOIN balance_anchors a ON a.id = c.anchor_id '
      'WHERE c.account_id = ?',
      variables: [Variable(accountId)],
    ).getSingleOrNull();
    if (pointer == null) {
      return const MissingBalance();
    }
    final anchorDate = pointer.data['anchor_date'] as String;
    if (asOf.compareTo(anchorDate) < 0) {
      // The anchor says nothing about the account before its own date.
      // A historical read before the anchor is Missing, never the anchor
      // balance (SPEC 4.3).
      return const MissingBalance();
    }
    final currency = Currency.of(pointer.data['currency'] as String);
    final sum = await _db.customSelect(
      'SELECT COALESCE(SUM(amount_minor), 0) AS delta FROM transactions '
      'WHERE account_id = ? AND deleted_at IS NULL '
      'AND date > ? AND date <= ?',
      variables: [Variable(accountId), Variable(anchorDate), Variable(asOf)],
    ).getSingle();
    final minor =
        (pointer.data['balance_minor'] as int) + (sum.data['delta'] as int);
    return KnownBalance(
      amount: Money.fromMinor(minor, currency),
      anchorDate: anchorDate,
    );
  }

  /// The number of live holdings. Home uses it to tell "no holdings" (Invested
  /// is zero) from "holdings exist, cost basis not read here" (Missing).
  Future<int> holdingCount() async {
    final row = await _db
        .customSelect(
          'SELECT COUNT(*) AS n FROM holdings WHERE deleted_at IS NULL',
        )
        .getSingle();
    return row.data['n'] as int;
  }

  /// The earliest live balance anchor date, for the MAX period.
  Future<String?> firstAnchorDate() async {
    final row = await _db
        .customSelect(
          'SELECT MIN(date) AS d FROM balance_anchors WHERE deleted_at IS NULL',
        )
        .getSingle();
    return row.data['d'] as String?;
  }

  /// X46, X48: the newest statement of one card, or null when none is stored.
  ///
  /// A statement is immutable evidence (DATABASE_DESIGN 4.2); the newest close
  /// date is the current one.
  Future<CardStatementRow?> latestCardStatement(String accountId) async {
    final row = await _db.customSelect(
      'SELECT id, account_id, close_date, due_date, full_amount_minor, '
      'minimum_minor, currency FROM card_statements '
      'WHERE account_id = ? AND deleted_at IS NULL '
      'ORDER BY close_date DESC, created_at DESC LIMIT 1',
      variables: <Variable<Object>>[Variable(accountId)],
    ).getSingleOrNull();
    if (row == null) {
      return null;
    }
    return CardStatementRow(
      id: row.data['id'] as String,
      accountId: row.data['account_id'] as String,
      closeDate: row.data['close_date'] as String,
      dueDate: row.data['due_date'] as String,
      fullAmountMinor: row.data['full_amount_minor'] as int,
      minimumMinor: row.data['minimum_minor'] as int,
      currency: row.data['currency'] as String,
    );
  }

  /// The live value rule of [accountId], or null when none is stored.
  Future<ValuationRuleRow?> ruleFor(String accountId) async {
    final row = await _db.customSelect(
      'SELECT id, account_id, method, parameters_json, revision '
      'FROM valuation_rules WHERE account_id = ? AND deleted_at IS NULL',
      variables: [Variable(accountId)],
    ).getSingleOrNull();
    if (row == null) {
      return null;
    }
    return ValuationRuleRow(
      id: row.data['id'] as String,
      accountId: row.data['account_id'] as String,
      method: row.data['method'] as String,
      parametersJson: row.data['parameters_json'] as String,
      revision: row.data['revision'] as int,
    );
  }

  /// Saves one value rule. Pass [current] to edit; null inserts a new row.
  ///
  /// The parameters are bounded JSON. The method comes from [kValueMethods];
  /// an unknown method is a programmer error, not a user state.
  WritePlan planSaveRule({
    required String id,
    required String accountId,
    required String method,
    required String parametersJson,
    ValuationRuleRow? current,
  }) {
    if (!kValueMethods.contains(method)) {
      throw ArgumentError.value(method, 'method', 'Unknown value method');
    }
    final decoded = jsonDecode(parametersJson);
    if (decoded is! Map<String, Object?>) {
      throw ArgumentError.value(
        parametersJson,
        'parametersJson',
        'Must be a JSON object',
      );
    }
    final now = _nowMs();
    if (current == null) {
      return WritePlan(
        changes: <ChangeLogEntry>[
          ChangeLogEntry(
            entityId: id,
            toRevision: 1,
            changeKind: 'create',
            afterJson: jsonEncode(<String, Object?>{
              'accountId': accountId,
              'method': method,
            }),
            schemaVersion: 1,
          ),
        ],
        apply: () async {
          await _db.customStatement(
            'INSERT INTO valuation_rules (id, created_at, updated_at, '
            'deleted_at, revision, account_id, method, parameters_json) '
            'VALUES (?, ?, ?, NULL, 1, ?, ?, ?)',
            [id, now, now, accountId, method, parametersJson],
          );
        },
      );
    }
    return WritePlan(
      changes: <ChangeLogEntry>[
        ChangeLogEntry(
          entityId: current.id,
          fromRevision: current.revision,
          toRevision: current.revision + 1,
          changeKind: 'edit',
          beforeJson: jsonEncode(<String, Object?>{'method': current.method}),
          afterJson: jsonEncode(<String, Object?>{'method': method}),
          schemaVersion: 1,
        ),
      ],
      apply: () async {
        await _db.customStatement(
          'UPDATE valuation_rules SET method = ?, parameters_json = ?, '
          'updated_at = ?, revision = revision + 1 WHERE id = ?',
          [method, parametersJson, now, current.id],
        );
      },
    );
  }

  /// The live card metadata of [accountId], or null when none is stored.
  Future<CardDetailsRow?> cardDetailsFor(String accountId) async {
    final row = await _db.customSelect(
      'SELECT id, account_id, credit_limit_minor, statement_day, due_day, '
      'minimum_rule_json, paying_account_id, annual_fee_minor, '
      'annual_fee_date, revision FROM card_details '
      'WHERE account_id = ? AND deleted_at IS NULL',
      variables: [Variable(accountId)],
    ).getSingleOrNull();
    if (row == null) {
      return null;
    }
    return CardDetailsRow(
      id: row.data['id'] as String,
      accountId: row.data['account_id'] as String,
      creditLimitMinor: row.data['credit_limit_minor'] as int,
      statementDay: row.data['statement_day'] as int,
      dueDay: row.data['due_day'] as int,
      minimumRuleJson: row.data['minimum_rule_json'] as String,
      payingAccountId: row.data['paying_account_id'] as String?,
      annualFeeMinor: row.data['annual_fee_minor'] as int?,
      annualFeeDate: row.data['annual_fee_date'] as String?,
      revision: row.data['revision'] as int,
    );
  }

  /// Saves one card metadata row. Pass [current] to edit; null inserts.
  ///
  /// The statement and due days are 1 to 31, as the table requires. A paying
  /// account cannot be the card itself.
  WritePlan planSaveCardDetails({
    required String id,
    required String accountId,
    required int creditLimitMinor,
    required int statementDay,
    required int dueDay,
    required String minimumRuleJson,
    String? payingAccountId,
    int? annualFeeMinor,
    String? annualFeeDate,
    CardDetailsRow? current,
  }) {
    if (creditLimitMinor < 0) {
      throw ArgumentError.value(
        creditLimitMinor,
        'creditLimitMinor',
        'Not negative',
      );
    }
    for (final day in <int>[statementDay, dueDay]) {
      if (day < 1 || day > 31) {
        throw ArgumentError.value(day, 'day', '1 to 31');
      }
    }
    final decoded = jsonDecode(minimumRuleJson);
    if (decoded is! Map<String, Object?>) {
      throw ArgumentError.value(
        minimumRuleJson,
        'minimumRuleJson',
        'Must be a JSON object',
      );
    }
    if ((annualFeeMinor == null) != (annualFeeDate == null)) {
      throw ArgumentError('The annual fee and its date go together');
    }
    if (payingAccountId != null && payingAccountId == accountId) {
      throw ArgumentError.value(
        payingAccountId,
        'payingAccountId',
        'Cannot be the card itself',
      );
    }
    final now = _nowMs();
    if (current == null) {
      return WritePlan(
        changes: <ChangeLogEntry>[
          ChangeLogEntry(
            entityId: id,
            toRevision: 1,
            changeKind: 'create',
            afterJson: jsonEncode(<String, Object?>{
              'accountId': accountId,
              'creditLimitMinor': creditLimitMinor,
              'statementDay': statementDay,
              'dueDay': dueDay,
            }),
            schemaVersion: 1,
          ),
        ],
        apply: () async {
          await _db.customStatement(
            'INSERT INTO card_details (id, created_at, updated_at, '
            'deleted_at, revision, account_id, credit_limit_minor, '
            'statement_day, due_day, minimum_rule_json, paying_account_id, '
            'annual_fee_minor, annual_fee_date) '
            'VALUES (?, ?, ?, NULL, 1, ?, ?, ?, ?, ?, ?, ?, ?)',
            [
              id,
              now,
              now,
              accountId,
              creditLimitMinor,
              statementDay,
              dueDay,
              minimumRuleJson,
              payingAccountId,
              annualFeeMinor,
              annualFeeDate,
            ],
          );
        },
      );
    }
    return WritePlan(
      changes: <ChangeLogEntry>[
        ChangeLogEntry(
          entityId: current.id,
          fromRevision: current.revision,
          toRevision: current.revision + 1,
          changeKind: 'edit',
          beforeJson: jsonEncode(<String, Object?>{
            'creditLimitMinor': current.creditLimitMinor,
          }),
          afterJson: jsonEncode(<String, Object?>{
            'creditLimitMinor': creditLimitMinor,
          }),
          schemaVersion: 1,
        ),
      ],
      apply: () async {
        await _db.customStatement(
          'UPDATE card_details SET credit_limit_minor = ?, statement_day = ?, '
          'due_day = ?, minimum_rule_json = ?, paying_account_id = ?, '
          'annual_fee_minor = ?, annual_fee_date = ?, updated_at = ?, '
          'revision = revision + 1 WHERE id = ?',
          [
            creditLimitMinor,
            statementDay,
            dueDay,
            minimumRuleJson,
            payingAccountId,
            annualFeeMinor,
            annualFeeDate,
            now,
            current.id,
          ],
        );
      },
    );
  }

  /// The live loan metadata of [accountId], or null when none is stored.
  Future<LoanDetailsRow?> loanDetailsFor(String accountId) async {
    final row = await _db.customSelect(
      'SELECT id, account_id, original_minor, rate_decimal, rate_type, '
      'next_reset_date, emi_minor, emi_day, end_date, prepayment_rule, '
      'paying_account_id, linked_asset_id, revision FROM loan_details '
      'WHERE account_id = ? AND deleted_at IS NULL',
      variables: [Variable(accountId)],
    ).getSingleOrNull();
    if (row == null) {
      return null;
    }
    return LoanDetailsRow(
      id: row.data['id'] as String,
      accountId: row.data['account_id'] as String,
      originalMinor: row.data['original_minor'] as int,
      rateDecimal: row.data['rate_decimal'] as String,
      rateType: row.data['rate_type'] as String,
      nextResetDate: row.data['next_reset_date'] as String?,
      emiMinor: row.data['emi_minor'] as int,
      emiDay: row.data['emi_day'] as int,
      endDate: row.data['end_date'] as String?,
      prepaymentRule: row.data['prepayment_rule'] as String?,
      payingAccountId: row.data['paying_account_id'] as String?,
      linkedAssetId: row.data['linked_asset_id'] as String?,
      revision: row.data['revision'] as int,
    );
  }

  /// Saves one loan metadata row. Pass [current] to edit; null inserts.
  WritePlan planSaveLoanDetails({
    required String id,
    required String accountId,
    required int originalMinor,
    required Decimal rate,
    required String rateType,
    required int emiMinor,
    required int emiDay,
    String? endDate,
    String? payingAccountId,
    LoanDetailsRow? current,
  }) {
    if (originalMinor < 0) {
      throw ArgumentError.value(originalMinor, 'originalMinor', 'Not negative');
    }
    if (rate < Decimal.zero) {
      throw ArgumentError.value(rate, 'rate', 'Not negative');
    }
    if (rateType != 'fixed' && rateType != 'floating') {
      throw ArgumentError.value(rateType, 'rateType', 'fixed or floating');
    }
    if (emiMinor < 0) {
      throw ArgumentError.value(emiMinor, 'emiMinor', 'Not negative');
    }
    if (emiDay < 1 || emiDay > 31) {
      throw ArgumentError.value(emiDay, 'emiDay', '1 to 31');
    }
    if (payingAccountId != null && payingAccountId == accountId) {
      throw ArgumentError.value(
        payingAccountId,
        'payingAccountId',
        'Cannot be the loan itself',
      );
    }
    final now = _nowMs();
    final rateText = rate.toString();
    if (current == null) {
      return WritePlan(
        changes: <ChangeLogEntry>[
          ChangeLogEntry(
            entityId: id,
            toRevision: 1,
            changeKind: 'create',
            afterJson: jsonEncode(<String, Object?>{
              'accountId': accountId,
              'originalMinor': originalMinor,
              'rate': rateText,
              'rateType': rateType,
            }),
            schemaVersion: 1,
          ),
        ],
        apply: () async {
          await _db.customStatement(
            'INSERT INTO loan_details (id, created_at, updated_at, '
            'deleted_at, revision, account_id, original_minor, rate_decimal, '
            'rate_type, next_reset_date, emi_minor, emi_day, end_date, '
            'prepayment_rule, paying_account_id, linked_asset_id) '
            'VALUES (?, ?, ?, NULL, 1, ?, ?, ?, ?, NULL, ?, ?, ?, NULL, ?, '
            'NULL)',
            [
              id,
              now,
              now,
              accountId,
              originalMinor,
              rateText,
              rateType,
              emiMinor,
              emiDay,
              endDate,
              payingAccountId,
            ],
          );
        },
      );
    }
    return WritePlan(
      changes: <ChangeLogEntry>[
        ChangeLogEntry(
          entityId: current.id,
          fromRevision: current.revision,
          toRevision: current.revision + 1,
          changeKind: 'edit',
          beforeJson: jsonEncode(<String, Object?>{
            'emiMinor': current.emiMinor,
          }),
          afterJson: jsonEncode(<String, Object?>{'emiMinor': emiMinor}),
          schemaVersion: 1,
        ),
      ],
      apply: () async {
        await _db.customStatement(
          'UPDATE loan_details SET original_minor = ?, rate_decimal = ?, '
          'rate_type = ?, emi_minor = ?, emi_day = ?, end_date = ?, '
          'paying_account_id = ?, updated_at = ?, revision = revision + 1 '
          'WHERE id = ?',
          [
            originalMinor,
            rateText,
            rateType,
            emiMinor,
            emiDay,
            endDate,
            payingAccountId,
            now,
            current.id,
          ],
        );
      },
    );
  }

  /// C01: creates an account (one authored row).
  WritePlan planCreateAccount({
    required String id,
    required String name,
    required String type,
    required String currency,
    String? institution,
    String ownershipPercent = '100',
    int? minimumBalanceMinor,
    int? overdraftLimitMinor,
    bool isLiability = false,
    bool isLiquid = false,
    bool includeInNetWorth = true,
  }) {
    final now = _nowMs();
    return WritePlan(
      changes: <ChangeLogEntry>[
        ChangeLogEntry(
          entityId: id,
          toRevision: 1,
          changeKind: 'create',
          afterJson: jsonEncode(<String, Object?>{
            'name': name,
            'type': type,
            'institution': institution,
          }),
          schemaVersion: 1,
        ),
      ],
      apply: () async {
        await _db.customStatement(
          'INSERT INTO accounts (id, created_at, updated_at, deleted_at, '
          'revision, name, type, currency, institution, '
          'ownership_percent_decimal, minimum_balance_minor, '
          'overdraft_limit_minor, is_liability, is_liquid, '
          'include_in_net_worth, archived) '
          'VALUES (?, ?, ?, NULL, 1, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 0)',
          [
            id,
            now,
            now,
            name,
            type,
            currency,
            institution,
            ownershipPercent,
            minimumBalanceMinor,
            overdraftLimitMinor,
            isLiability ? 1 : 0,
            isLiquid ? 1 : 0,
            includeInNetWorth ? 1 : 0,
          ],
        );
      },
    );
  }

  /// C01 opening balance: an immutable inclusive anchor, selected at once.
  ///
  /// G01-E: a zero is a real anchor. A correction passes [supersedesAnchorId]
  /// and becomes the new selected pointer (DATABASE_DESIGN 4.1).
  WritePlan planSetOpeningBalance({
    required String accountId,
    required String anchorId,
    required String date,
    required int balanceMinor,
    required String currency,
    String? supersedesAnchorId,
  }) {
    final now = _nowMs();
    return WritePlan(
      changes: <ChangeLogEntry>[
        ChangeLogEntry(
          entityId: anchorId,
          toRevision: 1,
          changeKind: 'create',
          afterJson: jsonEncode(<String, Object?>{
            'date': date,
            'balanceMinor': balanceMinor,
          }),
          schemaVersion: 1,
        ),
      ],
      apply: () async {
        final running = await _db.customSelect(
          'SELECT operation_id FROM operation_intents WHERE state = ? LIMIT 1',
          variables: [const Variable('running')],
        ).getSingleOrNull();
        if (running == null) {
          throw StateError('No running operation for the balance');
        }
        await _db.customStatement(
          'INSERT INTO balance_anchors (id, created_at, updated_at, '
          'deleted_at, revision, account_id, date, balance_minor, currency, '
          'source, source_identity_id, inclusive, supersedes_anchor_id) '
          'VALUES (?, ?, ?, NULL, 1, ?, ?, ?, ?, ?, NULL, 1, ?)',
          [
            anchorId,
            now,
            now,
            accountId,
            date,
            balanceMinor,
            currency,
            'manual',
            supersedesAnchorId,
          ],
        );
        await _db.customStatement(
          'DELETE FROM current_balance_anchors WHERE account_id = ?',
          [accountId],
        );
        await _db.customStatement(
          'INSERT INTO current_balance_anchors (account_id, anchor_id, '
          'selected_operation_id) VALUES (?, ?, ?)',
          [
            accountId,
            anchorId,
            running.data['operation_id'] as String,
          ],
        );
        await _db.customStatement(
          'INSERT INTO dependency_scopes (kind, scope_key) '
          'SELECT ?, ? WHERE NOT EXISTS (SELECT 1 FROM dependency_scopes '
          'WHERE kind = ? AND scope_key = ?)',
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
      },
    );
  }
}
