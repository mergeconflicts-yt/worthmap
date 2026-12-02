// SPEC 6.9; SCREENS X70; DECISIONS `CLOSED-G10`: the monthly close steps.
//
// Five steps: import statements, clear the Inbox, update values, check open
// items, then save. A step is done when its condition holds; a skipped step
// keeps that state. The month is closed only after the save step
// (`CLOSED-G10`), never when the earlier steps are done.
//
// The model carries counts and names only. The screen formats the words, so
// no user text is built here.

import '../../core/dates.dart';

/// SCREENS X70: the five steps in order.
enum CloseStepKind { statements, inbox, valueUpdates, openItems, save }

/// One step and its state.
final class CloseStep {
  const CloseStep({
    required this.kind,
    required this.done,
    required this.skipped,
    this.missingNames = const <String>[],
    this.count,
    this.total,
    this.secondCount,
  });

  final CloseStepKind kind;
  final bool done;
  final bool skipped;

  /// The names of the accounts or items that still need attention.
  final List<String> missingNames;

  /// A count for the step ("12 to check"), when one applies.
  final int? count;
  final int? total;

  /// A second count (open transfers), when it applies.
  final int? secondCount;

  /// SCREENS X70: every open step except the last has Skip.
  bool get canSkip => kind != CloseStepKind.save && !done && !skipped;

  /// A step counts as settled when it is done or skipped.
  bool get settled => done || skipped;
}

/// The plan of one month close.
final class MonthClosePlan {
  const MonthClosePlan({
    required this.month,
    required this.steps,
    required this.saved,
  });

  /// The first day of the month that is closed.
  final LocalDate month;
  final List<CloseStep> steps;

  /// True when a saved revision exists for the month (`CLOSED-G10`).
  final bool saved;

  /// The index of the current step: the first step that is not settled, or
  /// the last step when every earlier step is settled.
  int get currentIndex {
    for (var index = 0; index < steps.length; index++) {
      if (!steps[index].settled) {
        return index;
      }
    }
    return steps.length - 1;
  }

  /// True when the save step may run: the four earlier steps are settled.
  bool get canSave => steps
      .where((step) => step.kind != CloseStepKind.save)
      .every((step) => step.settled);

  /// A month is closed only after a saved revision.
  bool get isClosed => saved;
}

/// Builds the five steps of [month] from the recorded coverage.
///
/// [statementsMissing] names the accounts with no statement this month;
/// [staleValues] names the accounts whose value is older than the month end.
/// [skipped] holds the steps the person skipped earlier in this close.
MonthClosePlan planMonthClose({
  required LocalDate month,
  required List<String> statementsMissing,
  required int statementsTotal,
  required int inboxCount,
  required List<String> staleValues,
  required int? openReimbursements,
  required int? openTransfers,
  required bool saved,
  Set<CloseStepKind> skipped = const <CloseStepKind>{},
}) {
  CloseStep step(
    CloseStepKind kind, {
    required bool done,
    List<String> missingNames = const <String>[],
    int? count,
    int? total,
    int? secondCount,
  }) =>
      CloseStep(
        kind: kind,
        done: done,
        skipped: skipped.contains(kind) && !done,
        missingNames: missingNames,
        count: count,
        total: total,
        secondCount: secondCount,
      );

  return MonthClosePlan(
    month: month,
    saved: saved,
    steps: <CloseStep>[
      step(
        CloseStepKind.statements,
        done: statementsMissing.isEmpty,
        missingNames: statementsMissing,
        total: statementsTotal,
      ),
      step(
        CloseStepKind.inbox,
        done: inboxCount == 0,
        count: inboxCount,
      ),
      step(
        CloseStepKind.valueUpdates,
        done: staleValues.isEmpty,
        missingNames: staleValues,
      ),
      step(
        CloseStepKind.openItems,
        // An open item with no recorded read stays open: unknown is not zero.
        done: openReimbursements == 0 && openTransfers == 0,
        count: openReimbursements,
        secondCount: openTransfers,
      ),
      step(
        CloseStepKind.save,
        done: saved,
      ),
    ],
  );
}
