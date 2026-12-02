// SPEC 6.9; DECISIONS `CLOSED-G10`: the saved month close.
//
// One close writes one immutable revision. A later save adds the next
// sequence and links the revision before it; it never changes an older
// revision. `month_closes` holds the progress, `close_revisions` the saved
// result with its coverage and value state. Pins are the next piece
// (DECISIONS `CLOSE-PINS`).
library;

import 'package:drift/drift.dart';

import '../db/app_database.dart';
import '../db/command_repository.dart';
import 'write_plan.dart';

/// One saved close revision.
final class SavedClose {
  const SavedClose({
    required this.month,
    required this.sequence,
    required this.cutoffDate,
    required this.currency,
    required this.totalAssetsMinor,
    required this.totalLiabilitiesMinor,
    required this.valueState,
    required this.coverageJson,
    required this.resultJson,
  });

  /// `YYYY-MM`.
  final String month;
  final int sequence;
  final String cutoffDate;
  final String currency;

  /// Null when the value state is missing (`CLOSED-G10`).
  final int? totalAssetsMinor;
  final int? totalLiabilitiesMinor;

  /// `known`, `estimated` or `missing`.
  final String valueState;
  final String coverageJson;
  final String resultJson;
}

/// The saved progress of one month close (`CLOSED-G10`: steps 1–4 record
/// progress only; the month is closed only after the save step).
final class CloseProgress {
  const CloseProgress({
    required this.id,
    required this.revision,
    required this.stepsJson,
  });

  final String id;
  final int revision;

  /// `{"skipped":["inbox","valueUpdates"]}` (DECISIONS `CLOSE-PROGRESS`).
  final String stepsJson;
}

/// The close values the schema accepts.
const Set<String> closeValueStates = <String>{'known', 'estimated', 'missing'};

/// P4-21: the saved close revisions.
final class MonthCloseRepository {
  MonthCloseRepository({
    required AppDatabase db,
    required DateTime Function() clockUtc,
  })  : _db = db,
        _clockUtc = clockUtc;

  final AppDatabase _db;
  final DateTime Function() _clockUtc;

  /// The newest saved revision of [month], or null.
  Future<SavedClose?> latest(String month) async {
    final row = await _db.customSelect(
      'SELECT r.cutoff_date, r.sequence, r.currency, r.total_assets_minor, '
      'r.total_liabilities_minor, r.value_state, r.coverage_json, '
      'r.result_json FROM close_revisions r '
      'JOIN month_closes c ON c.id = r.close_id '
      'WHERE c.month = ? ORDER BY r.sequence DESC LIMIT 1',
      variables: <Variable<Object>>[Variable(month)],
    ).getSingleOrNull();
    if (row == null) {
      return null;
    }
    return SavedClose(
      month: month,
      sequence: row.read<int>('sequence'),
      cutoffDate: row.read<String>('cutoff_date'),
      currency: row.read<String>('currency'),
      totalAssetsMinor: row.readNullable<int>('total_assets_minor'),
      totalLiabilitiesMinor: row.readNullable<int>('total_liabilities_minor'),
      valueState: row.read<String>('value_state'),
      coverageJson: row.read<String>('coverage_json'),
      resultJson: row.read<String>('result_json'),
    );
  }

  /// True when a saved close exists for [month] (`CLOSED-G10`).
  Future<bool> isClosed(String month) async => await latest(month) != null;

  /// The saved progress of [month], or null when no step was recorded.
  Future<CloseProgress?> progress(String month) async {
    final row = await _db.customSelect(
      'SELECT id, revision, steps_json FROM month_closes WHERE month = ?',
      variables: <Variable<Object>>[Variable(month)],
    ).getSingleOrNull();
    if (row == null) {
      return null;
    }
    return CloseProgress(
      id: row.read<String>('id'),
      revision: row.read<int>('revision'),
      stepsJson: row.read<String>('steps_json'),
    );
  }

  /// The newest ChangeLog row of [entityId], or null when none exists.
  ///
  /// A close pins these rows: the exact authored revision it consumed
  /// (`CLOSED-G10`, DATABASE_DESIGN 8).
  Future<int?> latestChangeLogId(String entityId) async {
    final row = await _db.customSelect(
      'SELECT id FROM change_log WHERE entity_id = ? ORDER BY id DESC LIMIT 1',
      variables: <Variable<Object>>[Variable(entityId)],
    ).getSingleOrNull();
    return row?.read<int>('id');
  }

  /// The pinned evidence of one saved revision, oldest first.
  Future<List<int>> pinsFor(String revisionId) async {
    final rows = await _db.customSelect(
      'SELECT change_log_id FROM close_entity_inputs '
      'WHERE close_revision_id = ? ORDER BY change_log_id',
      variables: <Variable<Object>>[Variable(revisionId)],
    ).get();
    return <int>[for (final row in rows) row.read<int>('change_log_id')];
  }

  /// Records the skipped steps of [month]. This writes progress only; it never
  /// closes the month (`CLOSED-G10`).
  ///
  /// [expectedRevision] is the current progress revision, or null when the
  /// month has no progress row yet. A stale revision writes nothing.
  WritePlan planSaveProgress({
    required String closeId,
    required String month,
    required String stepsJson,
    required int? expectedRevision,
  }) {
    if (!stepsJson.startsWith('{')) {
      throw ArgumentError.value(
        stepsJson,
        'stepsJson',
        'Must be a JSON object',
      );
    }
    final now = _clockUtc().millisecondsSinceEpoch;
    return WritePlan(
      changes: <ChangeLogEntry>[
        ChangeLogEntry(
          entityId: closeId,
          toRevision: (expectedRevision ?? 0) + 1,
          fromRevision: expectedRevision,
          changeKind: expectedRevision == null ? 'create' : 'edit',
          afterJson: stepsJson,
          schemaVersion: 1,
        ),
      ],
      apply: () async {
        if (expectedRevision == null) {
          await _db.customStatement(
            'INSERT INTO month_closes (id, created_at, updated_at, '
            'deleted_at, revision, month, started_at, steps_json) '
            'VALUES (?, ?, ?, NULL, 1, ?, ?, ?)',
            <Object?>[closeId, now, now, month, now, stepsJson],
          );
          return;
        }
        final changed = await _db.customUpdate(
          'UPDATE month_closes SET steps_json = ?, updated_at = ?, '
          'revision = revision + 1 WHERE id = ? AND revision = ?',
          variables: <Variable<Object>>[
            Variable(stepsJson),
            Variable(now),
            Variable(closeId),
            Variable(expectedRevision),
          ],
        );
        if (changed == 0) {
          throw StateError('The progress revision is stale');
        }
      },
    );
  }

  /// Prepares one save: the progress row and the next immutable revision.
  ///
  /// The totals are null exactly when [valueState] is missing (schema check).
  /// A second save for the same month adds sequence 2 and links sequence 1.
  WritePlan planSaveClose({
    required String closeId,
    required String revisionId,
    required String month,
    required String cutoffDate,
    required String currency,
    required int? totalAssetsMinor,
    required int? totalLiabilitiesMinor,
    required String valueState,
    required String coverageJson,
    required String resultJson,
    required String stepsJson,
    required String operationId,
    required int sourceCommitSequence,
    List<int> pins = const <int>[],
    int methodVersion = 1,
  }) {
    if (!closeValueStates.contains(valueState)) {
      throw ArgumentError.value(valueState, 'valueState', 'Unknown state');
    }
    final totalsNull =
        totalAssetsMinor == null && totalLiabilitiesMinor == null;
    final totalsSet = totalAssetsMinor != null && totalLiabilitiesMinor != null;
    if (valueState == 'missing' ? !totalsNull : !totalsSet) {
      throw ArgumentError(
        'A missing close has no totals; a known or estimated close has both',
      );
    }
    final now = _clockUtc().millisecondsSinceEpoch;
    return WritePlan(
      changes: <ChangeLogEntry>[
        ChangeLogEntry(
          entityId: closeId,
          toRevision: 1,
          changeKind: 'create',
          afterJson: '{"month":"$month"}',
          schemaVersion: 1,
        ),
      ],
      apply: () async {
        final existing = await _db.customSelect(
          'SELECT revision FROM month_closes WHERE id = ?',
          variables: <Variable<Object>>[Variable(closeId)],
        ).getSingleOrNull();
        if (existing == null) {
          await _db.customStatement(
            'INSERT INTO month_closes (id, created_at, updated_at, deleted_at, '
            'revision, month, started_at, steps_json) '
            'VALUES (?, ?, ?, NULL, 1, ?, ?, ?)',
            <Object?>[closeId, now, now, month, now, stepsJson],
          );
        } else {
          await _db.customStatement(
            'UPDATE month_closes SET updated_at = ?, revision = revision + 1, '
            'steps_json = ? WHERE id = ?',
            <Object?>[now, stepsJson, closeId],
          );
        }

        final last = await _db.customSelect(
          'SELECT id, sequence FROM close_revisions WHERE close_id = ? '
          'ORDER BY sequence DESC LIMIT 1',
          variables: <Variable<Object>>[Variable(closeId)],
        ).getSingleOrNull();
        final sequence = last?.read<int>('sequence') ?? 0;
        final previous = last?.read<String>('id');

        await _db.customStatement(
          'INSERT INTO close_revisions (id, close_id, sequence, '
          'previous_revision_id, cutoff_date, saved_at, source_commit_sequence, '
          'method_version, operation_id, currency, total_assets_minor, '
          'total_liabilities_minor, value_state, coverage_json, result_json) '
          'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
          <Object?>[
            revisionId,
            closeId,
            sequence + 1,
            previous,
            cutoffDate,
            now,
            sourceCommitSequence,
            methodVersion,
            operationId,
            currency,
            totalAssetsMinor,
            totalLiabilitiesMinor,
            valueState,
            coverageJson,
            resultJson,
          ],
        );
        // The pins follow the revision: they name it, so they cannot come
        // first (`close_entity_inputs` references `close_revisions`).
        for (final pin in pins) {
          await _db.customStatement(
            'INSERT INTO close_entity_inputs (close_revision_id, '
            'change_log_id) VALUES (?, ?)',
            <Object?>[revisionId, pin],
          );
        }
      },
    );
  }
}
