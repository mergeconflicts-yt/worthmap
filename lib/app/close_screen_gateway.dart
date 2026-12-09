// SPEC 6.9; SCREENS X70, X71; DECISIONS `CLOSED-G10`, `CLOSE-PROGRESS`,
// `CLOSE-REVISIONS`: the app composition of the month close.
//
// X70 reads one plan of five steps and writes progress only when a step is
// skipped. X71 reads the saved month summary. "Save and finish" writes the
// progress row and one immutable revision together, then asks for a snapshot;
// a failed snapshot keeps the close (`CLOSED-G10`).
library;

import 'dart:convert';

import '../core/dates.dart';
import '../data/db/command_repository.dart';
import '../data/repositories/month_close.dart';
import '../data/repositories/write_plan.dart';
import '../domain/month_close/month_close.dart';
import '../features/plan/close_summary.dart';
import '../features/plan/x70_close.dart';
import '../features/wealth/wealth_models.dart';
import 'close_gateway.dart';
import 'close_summary_gateway.dart';

/// The close screens over the recorded coverage, progress and summary.
final class SqlCloseScreenGateway implements CloseScreenGateway {
  SqlCloseScreenGateway({
    required this.coverage,
    required this.monthCloses,
    required this.monthSummary,
    required this.wealth,
    required this.commands,
    required this.today,
    required this.closeMonth,
    required this.newId,
    required this.newOperationId,
    this.currencyCode = 'USD',
    this.onSaved,
  });

  final CloseCoverageGateway coverage;
  final MonthCloseRepository monthCloses;
  final CloseSummaryGateway monthSummary;
  final WealthGateway wealth;
  final CommandRepository commands;
  final LocalDate Function() today;
  final LocalDate Function(LocalDate today) closeMonth;
  final String Function() newId;
  final String Function() newOperationId;
  final String currencyCode;

  /// Requests one recovery snapshot after the close commits. A snapshot
  /// failure keeps the close (`CLOSED-G10`, `CLOSED-G11`).
  final Future<void> Function()? onSaved;

  @override
  Future<CloseScreenView?> load() async {
    final read = await coverage.load();
    if (read == null) {
      return null;
    }
    return CloseScreenView(
      plan: planClose(read),
      currencyCode: currencyCode,
      saved: read.saved,
    );
  }

  @override
  Future<MonthSummary?> summary() => monthSummary.load();

  @override
  Future<void> skip(CloseStepKind kind) async {
    final read = await coverage.load();
    if (read == null) {
      return;
    }
    final key = monthKey(read.month);
    final progress = await monthCloses.progress(key);
    final skipped = <CloseStepKind>{
      ...skippedSteps(progress?.stepsJson),
      kind,
    };
    final operationId = newOperationId();
    final plan = monthCloses.planSaveProgress(
      closeId: progress?.id ?? newId(),
      month: key,
      stepsJson: skippedJson(skipped),
      expectedRevision: progress?.revision,
    );
    await _run(
      commandType: 'close.skip',
      formType: 'close',
      plan: plan,
      resultJson: '{"skipped":"${kind.name}"}',
      operationId: operationId,
    );
  }

  @override
  Future<void> save() async {
    final read = await coverage.load();
    if (read == null) {
      return;
    }
    final key = monthKey(read.month);
    final progress = await monthCloses.progress(key);
    final monthEnd = LocalDate(
      read.month.year,
      read.month.month,
      _daysInMonth(read.month.year, read.month.month),
    );
    final summaryRead = await monthSummary.load();
    final wealthRead = await wealth.load(
      WealthPeriod.oneMonth,
      asOf: monthEnd,
    );
    final known = wealthRead.netWorthMinor != null;
    // A close pins the anchors it consumed. A pin failure fails the close
    // (`CLOSED-G10`), so a missing row throws before any write.
    final pins = <int>[];
    for (final account in read.accounts) {
      final anchorId = account.anchorId;
      if (anchorId == null) {
        continue;
      }
      final pin = await monthCloses.latestChangeLogId(anchorId);
      if (pin == null) {
        throw StateError('No evidence for an anchor');
      }
      pins.add(pin);
    }
    final operationId = newOperationId();
    final plan = monthCloses.planSaveClose(
      closeId: progress?.id ?? newId(),
      revisionId: newId(),
      month: key,
      cutoffDate: monthEnd.toString(),
      currency: currencyCode,
      totalAssetsMinor: known ? wealthRead.ownMinor : null,
      totalLiabilitiesMinor: known ? wealthRead.oweMinor : null,
      valueState: known ? 'known' : 'missing',
      coverageJson: jsonEncode(<String, Object?>{
        'accounts': <String>[
          for (final account in read.accounts) account.name,
        ],
        'statementsMissing': read.statementsMissing,
        'inboxCount': read.inboxCount,
      }),
      resultJson: jsonEncode(<String, Object?>{
        'keptMinor': summaryRead?.kept?.minor,
        'moneyInMinor': summaryRead?.moneyIn?.minor,
        'spentMinor': summaryRead?.spent?.minor,
        'netWorthMinor': summaryRead?.netWorth?.minor,
      }),
      stepsJson: progress?.stepsJson ?? skippedJson(const <CloseStepKind>{}),
      operationId: operationId,
      sourceCommitSequence: 0,
      pins: pins,
    );
    await _run(
      commandType: 'close.save',
      formType: 'close',
      plan: plan,
      resultJson: '{"close":"$key"}',
      operationId: operationId,
    );
    try {
      await onSaved?.call();
    } on Object {
      // A snapshot failure is a separate local state and never undoes the
      // saved close (`CLOSED-G10`).
    }
  }

  Future<void> _run({
    required String commandType,
    required String formType,
    required WritePlan plan,
    required String resultJson,
    required String operationId,
  }) async {
    await commands.prepare(
      operationId: operationId,
      commandType: commandType,
      draftId: newId(),
      formType: formType,
      payloadJson: '{"v":1}',
      payloadVersion: 1,
      codecVersion: 1,
      schemaVersion: 1,
    );
    try {
      await commands.execute(
        operationId: operationId,
        changes: plan.changes,
        effects: plan.apply,
        resultJson: resultJson,
      );
    } on Object {
      final receipt = await commands.receiptOf(operationId);
      if (receipt == null) {
        rethrow;
      }
    }
  }

  /// The last day number of a month. The app layer may read the calendar;
  /// the domain keeps its own date maths.
  static int _daysInMonth(int year, int month) =>
      DateTime(year, month + 1, 0).day;
}
