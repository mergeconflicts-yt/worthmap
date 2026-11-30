// P4-09 (SPEC 9.5; DATABASE_DESIGN 4.11; DECISIONS `CLOSED-G09-EXPECTED`):
// shares-from-work reads and prepared writes.
//
// A grant names its equity plan account and its security. A schedule holds the
// RRULE, the shares per event and the tax method only. An event is Expected
// until a confirmation records the shares received, the shares sold for tax
// and the withholding. This file writes no holding, lot or cash row: the
// confirmation that creates them is a later linked event (F13).
//
// Shares stay exact `Decimal` text; money stays integer minor units. No
// formatting and no logs (AGENTS 2.6).
library;

import 'dart:convert';

import 'package:decimal/decimal.dart';
import 'package:drift/drift.dart';

import '../../core/dates.dart';
import '../../domain/periods/period_math.dart';
import '../../domain/periods/period_range.dart';
import '../../domain/wealth/equity_expected.dart';
import '../db/app_database.dart';
import '../db/command_repository.dart';
import 'occurrences.dart';
import 'write_plan.dart';

/// One authored equity grant with its security and account names.
final class EquityGrantRow {
  const EquityGrantRow({
    required this.id,
    required this.accountId,
    required this.accountName,
    required this.employer,
    required this.securityId,
    required this.symbol,
    required this.securityName,
    required this.currency,
    required this.type,
    required this.grantDate,
    required this.totalSharesDecimal,
  });

  final String id;
  final String accountId;
  final String accountName;
  final String employer;
  final String securityId;
  final String symbol;
  final String securityName;

  /// The security currency (the plan currency).
  final String currency;

  /// `rsu`, `espp`, `option` or `other`.
  final String type;
  final String grantDate;

  /// The grant size as exact text.
  final String totalSharesDecimal;
}

/// One authored vest schedule.
final class VestScheduleRow {
  const VestScheduleRow({
    required this.id,
    required this.grantId,
    required this.rrule,
    required this.sharesPerEventDecimal,
    required this.firstDate,
    required this.lastDate,
    required this.taxWithholdingMethod,
  });

  final String id;
  final String grantId;
  final String rrule;
  final String sharesPerEventDecimal;
  final String firstDate;
  final String? lastDate;

  /// `sellToCover`, `netShares`, `none` or `unknown`. It holds no amount.
  final String taxWithholdingMethod;
}

/// One authored vest event.
final class VestEventRow {
  const VestEventRow({
    required this.id,
    required this.grantId,
    required this.date,
    required this.sharesExpectedDecimal,
    required this.currency,
    required this.status,
    this.sharesReceivedDecimal,
    this.sharesSoldForTaxDecimal,
    this.taxWithheldMinor,
  });

  final String id;
  final String grantId;
  final String date;
  final String sharesExpectedDecimal;
  final String? sharesReceivedDecimal;
  final String? sharesSoldForTaxDecimal;
  final int? taxWithheldMinor;
  final String currency;

  /// `upcoming`, `toConfirm`, `confirmed` or `skipped`.
  final String status;

  bool get isConfirmed => status == 'confirmed';
}

/// The tax methods the schema accepts (SPEC 9.5).
const Set<String> vestTaxMethods = <String>{
  'sellToCover',
  'netShares',
  'none',
  'unknown',
};

/// The event states the schema accepts (SPEC 9.5).
const Set<String> vestStatuses = <String>{
  'upcoming',
  'toConfirm',
  'confirmed',
  'skipped',
};

/// The grant types the schema accepts (SPEC 9.5).
const Set<String> equityGrantTypes = <String>{'rsu', 'espp', 'option', 'other'};

/// The schedule slots, bounded to the last date or four years.
List<LocalDate> vestScheduleSlots(VestScheduleRow schedule) {
  final first = LocalDate.parse(schedule.firstDate);
  final last = schedule.lastDate == null
      ? addDays(first, 365 * 4)
      : LocalDate.parse(schedule.lastDate!);
  if (last.compareTo(first) < 0) {
    return const <LocalDate>[];
  }
  final slots = RecurrenceRule.parse(schedule.rrule).slotsIn(
    DateRange(first, last),
    start: first,
    end: last,
  );
  return slots.length > 500 ? slots.sublist(0, 500) : slots;
}

/// Shares-from-work reads and prepared writes.
final class EquityRepository {
  EquityRepository({
    required AppDatabase db,
    required DateTime Function() clockUtc,
  })  : _db = db,
        _clockUtc = clockUtc;

  final AppDatabase _db;
  final DateTime Function() _clockUtc;

  int _nowMs() => _clockUtc().millisecondsSinceEpoch;

  /// Every live grant with its account and security names.
  Future<List<EquityGrantRow>> grants() async {
    final rows = await _db
        .customSelect(
          'SELECT g.id, g.account_id, a.name AS account_name, g.employer, '
          'g.security_id, s.symbol, s.name AS security_name, s.currency, '
          'g.type, g.grant_date, g.total_shares_decimal '
          'FROM equity_grants g '
          'JOIN accounts a ON a.id = g.account_id '
          'JOIN securities s ON s.id = g.security_id '
          'WHERE g.deleted_at IS NULL AND a.deleted_at IS NULL '
          'AND s.deleted_at IS NULL '
          'ORDER BY g.grant_date DESC, s.symbol',
        )
        .get();
    return <EquityGrantRow>[
      for (final row in rows)
        EquityGrantRow(
          id: row.data['id'] as String,
          accountId: row.data['account_id'] as String,
          accountName: row.data['account_name'] as String,
          employer: row.data['employer'] as String,
          securityId: row.data['security_id'] as String,
          symbol: row.data['symbol'] as String,
          securityName: row.data['security_name'] as String,
          currency: row.data['currency'] as String,
          type: row.data['type'] as String,
          grantDate: row.data['grant_date'] as String,
          totalSharesDecimal: row.data['total_shares_decimal'] as String,
        ),
    ];
  }

  /// One live grant, or null when it is absent or deleted.
  Future<EquityGrantRow?> grantById(String id) async {
    final rows = await grants();
    for (final grant in rows) {
      if (grant.id == id) {
        return grant;
      }
    }
    return null;
  }

  /// The live schedules of one grant, first date first.
  Future<List<VestScheduleRow>> schedulesFor(String grantId) async {
    final rows = await _db.customSelect(
      'SELECT id, grant_id, rrule, shares_per_event_decimal, first_date, '
      'last_date, tax_withholding_method FROM vest_schedules '
      'WHERE grant_id = ? AND deleted_at IS NULL ORDER BY first_date',
      variables: <Variable<Object>>[Variable(grantId)],
    ).get();
    return <VestScheduleRow>[
      for (final row in rows)
        VestScheduleRow(
          id: row.data['id'] as String,
          grantId: row.data['grant_id'] as String,
          rrule: row.data['rrule'] as String,
          sharesPerEventDecimal: row.data['shares_per_event_decimal'] as String,
          firstDate: row.data['first_date'] as String,
          lastDate: row.data['last_date'] as String?,
          taxWithholdingMethod: row.data['tax_withholding_method'] as String,
        ),
    ];
  }

  /// Every live event of one grant, oldest first.
  Future<List<VestEventRow>> eventsFor(String grantId) async {
    final rows = await _db.customSelect(
      'SELECT id, grant_id, date, shares_expected_decimal, '
      'shares_received_decimal, shares_sold_for_tax_decimal, '
      'tax_withheld_minor, currency, status FROM vest_events '
      'WHERE grant_id = ? AND deleted_at IS NULL ORDER BY date',
      variables: <Variable<Object>>[Variable(grantId)],
    ).get();
    return <VestEventRow>[
      for (final row in rows)
        VestEventRow(
          id: row.data['id'] as String,
          grantId: row.data['grant_id'] as String,
          date: row.data['date'] as String,
          sharesExpectedDecimal: row.data['shares_expected_decimal'] as String,
          sharesReceivedDecimal: row.data['shares_received_decimal'] as String?,
          sharesSoldForTaxDecimal:
              row.data['shares_sold_for_tax_decimal'] as String?,
          taxWithheldMinor: row.data['tax_withheld_minor'] as int?,
          currency: row.data['currency'] as String,
          status: row.data['status'] as String,
        ),
    ];
  }

  /// One live event by its grant and date, or null.
  ///
  /// The schedule read uses this to find the event that a passed date already
  /// created, so a second generation writes no second row (F13-B).
  Future<VestEventRow?> eventOn(String grantId, String date) async {
    final rows = await eventsFor(grantId);
    for (final event in rows) {
      if (event.date == date) {
        return event;
      }
    }
    return null;
  }

  /// One grant with its schedule and the security link.
  WritePlan planCreateGrant({
    required String id,
    required String accountId,
    required String employer,
    required String securityId,
    required String type,
    required String grantDate,
    required String totalSharesDecimal,
  }) {
    _requireType(type);
    final shares = _positive(totalSharesDecimal, 'totalSharesDecimal');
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
            'type': type,
          }),
          schemaVersion: 1,
        ),
      ],
      apply: () async {
        await _db.customStatement(
          'INSERT INTO equity_grants (id, created_at, updated_at, '
          'deleted_at, revision, account_id, employer, security_id, type, '
          'grant_date, total_shares_decimal) '
          'VALUES (?, ?, ?, NULL, 1, ?, ?, ?, ?, ?, ?)',
          [
            id,
            now,
            now,
            accountId,
            employer,
            securityId,
            type,
            grantDate,
            shares.toString(),
          ],
        );
      },
    );
  }

  /// One schedule for a grant: the RRULE, the shares per event and the tax
  /// method.
  WritePlan planCreateSchedule({
    required String id,
    required String grantId,
    required String rrule,
    required String sharesPerEventDecimal,
    required String firstDate,
    String? lastDate,
    required String taxWithholdingMethod,
  }) {
    if (!vestTaxMethods.contains(taxWithholdingMethod)) {
      throw ArgumentError.value(
        taxWithholdingMethod,
        'taxWithholdingMethod',
        'Unknown method',
      );
    }
    if (lastDate != null && lastDate.compareTo(firstDate) < 0) {
      throw ArgumentError.value(lastDate, 'lastDate', 'Before the first date');
    }
    final shares = _positive(sharesPerEventDecimal, 'sharesPerEventDecimal');
    final now = _nowMs();
    return WritePlan(
      changes: <ChangeLogEntry>[
        ChangeLogEntry(
          entityId: id,
          toRevision: 1,
          changeKind: 'create',
          afterJson: jsonEncode(<String, Object?>{'grantId': grantId}),
          schemaVersion: 1,
        ),
      ],
      apply: () async {
        await _db.customStatement(
          'INSERT INTO vest_schedules (id, created_at, updated_at, '
          'deleted_at, revision, grant_id, rrule, shares_per_event_decimal, '
          'first_date, last_date, tax_withholding_method) '
          'VALUES (?, ?, ?, NULL, 1, ?, ?, ?, ?, ?, ?)',
          [
            id,
            now,
            now,
            grantId,
            rrule,
            shares.toString(),
            firstDate,
            lastDate,
            taxWithholdingMethod,
          ],
        );
      },
    );
  }

  /// One Expected event (SPEC 9.5: `upcoming` or `toConfirm`).
  WritePlan planCreateEvent({
    required String id,
    required String grantId,
    required String date,
    required String sharesExpectedDecimal,
    required String currency,
    String status = 'upcoming',
  }) {
    if (status != 'upcoming' && status != 'toConfirm') {
      throw ArgumentError.value(status, 'status', 'Not an Expected state');
    }
    final shares = _positive(sharesExpectedDecimal, 'sharesExpectedDecimal');
    final now = _nowMs();
    return WritePlan(
      changes: <ChangeLogEntry>[
        ChangeLogEntry(
          entityId: id,
          toRevision: 1,
          changeKind: 'create',
          afterJson: jsonEncode(<String, Object?>{
            'grantId': grantId,
            'date': date,
          }),
          schemaVersion: 1,
        ),
      ],
      apply: () async {
        await _db.customStatement(
          'INSERT INTO vest_events (id, created_at, updated_at, deleted_at, '
          'revision, grant_id, date, shares_expected_decimal, '
          'shares_received_decimal, shares_sold_for_tax_decimal, '
          'tax_withheld_minor, currency, status) '
          'VALUES (?, ?, ?, NULL, 1, ?, ?, ?, NULL, NULL, NULL, ?, ?)',
          [id, now, now, grantId, date, shares.toString(), currency, status],
        );
      },
    );
  }

  /// One `toConfirm` event for each passed schedule slot that has no event.
  ///
  /// Generation writes no holding, lot or cash row and no Inbox row of its own;
  /// a repeated call returns no plan for a date that already has one (F13-B).
  List<WritePlan> planPassedEvents({
    required EquityGrantRow grant,
    required VestScheduleRow schedule,
    required List<VestEventRow> events,
    required LocalDate today,
    required String Function() newId,
  }) {
    final dates = confirmationDates(
      slots: vestScheduleSlots(schedule),
      eventDates: <String>{for (final event in events) event.date},
      today: today,
    );
    return <WritePlan>[
      for (final date in dates)
        planCreateEvent(
          id: newId(),
          grantId: grant.id,
          date: date.toString(),
          sharesExpectedDecimal: schedule.sharesPerEventDecimal,
          currency: grant.currency,
          status: 'toConfirm',
        ),
    ];
  }

  /// Confirms one event: the shares received, the shares sold for tax and the
  /// withholding. An unknown withholding stays null (SPEC 9.5).
  ///
  /// The schema stores no amount for a sold share count; the caller passes
  /// both or neither. The event keeps one row and bumps its revision.
  WritePlan planConfirmEvent({
    required String id,
    required String grantId,
    required String date,
    required String sharesReceivedDecimal,
    String? sharesSoldForTaxDecimal,
    int? taxWithheldMinor,
  }) {
    final received = _positive(sharesReceivedDecimal, 'sharesReceivedDecimal');
    final sold = sharesSoldForTaxDecimal == null
        ? null
        : _positive(sharesSoldForTaxDecimal, 'sharesSoldForTaxDecimal');
    if ((sold == null) != (taxWithheldMinor == null)) {
      throw ArgumentError(
        'sharesSoldForTaxDecimal and taxWithheldMinor go together',
      );
    }
    if (sold != null && sold > received) {
      throw ArgumentError.value(
        sharesSoldForTaxDecimal,
        'sharesSoldForTaxDecimal',
        'More shares than received',
      );
    }
    if (taxWithheldMinor != null && taxWithheldMinor < 0) {
      throw ArgumentError.value(
        taxWithheldMinor,
        'taxWithheldMinor',
        'Negative amount',
      );
    }
    final now = _nowMs();
    return WritePlan(
      changes: <ChangeLogEntry>[
        ChangeLogEntry(
          entityId: id,
          fromRevision: 1,
          toRevision: 2,
          changeKind: 'edit',
          afterJson: jsonEncode(<String, Object?>{
            'status': 'confirmed',
            'sharesReceived': received.toString(),
          }),
          schemaVersion: 1,
        ),
      ],
      apply: () async {
        final updated = await _db.customUpdate(
          'UPDATE vest_events SET status = ?, shares_received_decimal = ?, '
          'shares_sold_for_tax_decimal = ?, tax_withheld_minor = ?, '
          'updated_at = ?, revision = revision + 1 '
          'WHERE id = ? AND grant_id = ? AND date = ? '
          'AND deleted_at IS NULL AND status <> ?',
          variables: <Variable<Object>>[
            const Variable('confirmed'),
            Variable(received.toString()),
            Variable(sold?.toString()),
            Variable(taxWithheldMinor),
            Variable(now),
            Variable(id),
            Variable(grantId),
            Variable(date),
            const Variable('confirmed'),
          ],
        );
        if (updated == 0) {
          throw StateError('Vest event not found or already confirmed');
        }
      },
    );
  }

  void _requireType(String type) {
    if (!equityGrantTypes.contains(type)) {
      throw ArgumentError.value(type, 'type', 'Unknown grant type');
    }
  }

  Decimal _positive(String value, String name) {
    final Decimal parsed;
    try {
      parsed = Decimal.parse(value);
    } on Object {
      throw ArgumentError.value(value, name, 'Not a decimal');
    }
    if (parsed <= Decimal.zero) {
      throw ArgumentError.value(value, name, 'Not positive');
    }
    return parsed;
  }
}
