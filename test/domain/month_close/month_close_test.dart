// SPEC 6.9; SCREENS X70; DECISIONS `CLOSED-G10`: the monthly close steps.
//
// The steps follow the recorded coverage; a skipped step keeps that state.
// The month is closed only after the save step.

import 'package:contour/core/dates.dart';
import 'package:contour/domain/month_close/month_close.dart';
import 'package:flutter_test/flutter_test.dart';

final LocalDate september = LocalDate(2026, 9, 1);

MonthClosePlan plan({
  List<String> statementsMissing = const <String>[],
  int statementsTotal = 4,
  int inboxCount = 0,
  List<String> staleValues = const <String>[],
  int? openReimbursements = 0,
  int? openTransfers = 0,
  bool saved = false,
  Set<CloseStepKind> skipped = const <CloseStepKind>{},
}) =>
    planMonthClose(
      month: september,
      statementsMissing: statementsMissing,
      statementsTotal: statementsTotal,
      inboxCount: inboxCount,
      staleValues: staleValues,
      openReimbursements: openReimbursements,
      openTransfers: openTransfers,
      saved: saved,
      skipped: skipped,
    );

void main() {
  test('the plan has the five steps in order', () {
    final value = plan();
    final kinds = <CloseStepKind>[for (final step in value.steps) step.kind];
    expect(kinds, <CloseStepKind>[
      CloseStepKind.statements,
      CloseStepKind.inbox,
      CloseStepKind.valueUpdates,
      CloseStepKind.openItems,
      CloseStepKind.save,
    ]);
    expect(value.currentIndex, 4);
    expect(value.canSave, isTrue);
    expect(value.isClosed, isFalse);
  });

  test('the first open step is the current step', () {
    final value = plan(
      statementsMissing: <String>['Visa card'],
      inboxCount: 12,
    );

    expect(value.steps.first.done, isFalse);
    expect(value.steps.first.missingNames, <String>['Visa card']);
    expect(value.currentIndex, 0);
    expect(value.canSave, isFalse);
    expect(value.isClosed, isFalse);
  });

  test('an earlier done step moves the current step forward', () {
    final value = plan(inboxCount: 12);
    expect(value.steps.first.done, isTrue);
    expect(value.currentIndex, 1);
    expect(value.steps[1].count, 12);
  });

  test('a skipped step settles and can skip again no longer', () {
    final value = plan(
      inboxCount: 12,
      skipped: <CloseStepKind>{CloseStepKind.inbox},
    );

    expect(value.steps[1].skipped, isTrue);
    expect(value.steps[1].canSkip, isFalse);
    expect(value.currentIndex, 4);
    expect(value.canSave, isTrue);
  });

  test('the save step never skips', () {
    final value = plan(saved: false);
    expect(value.steps.last.canSkip, isFalse);
    expect(value.steps.last.canSkip, isFalse);
  });

  test('a saved month is closed', () {
    final value = plan(saved: true);
    expect(value.isClosed, isTrue);
    expect(value.steps.last.done, isTrue);
    expect(value.currentIndex, 4);
  });

  test('an unrecorded open item keeps the step open', () {
    final value = plan(openReimbursements: null, openTransfers: null);
    expect(value.steps[3].done, isFalse);
    expect(value.steps[3].count, isNull);
    expect(value.canSave, isFalse);
  });

  test('open items keep the step open', () {
    final value = plan(openReimbursements: 1, openTransfers: 0);
    expect(value.steps[3].done, isFalse);
    expect(value.steps[3].count, 1);
    expect(value.steps[3].secondCount, 0);
    expect(value.currentIndex, 3);
  });

  test('stale values name the accounts', () {
    final value = plan(staleValues: <String>['Pension']);
    expect(value.steps[2].done, isFalse);
    expect(value.steps[2].missingNames, <String>['Pension']);
  });
}
