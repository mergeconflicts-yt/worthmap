// SPEC 6.9; SCREENS X70; DECISIONS `CLOSE-STEPS`, `CLOSE-COVERAGE-SOURCES`:
// the close coverage and its plan.
//
// An anchor in the month covers the statement and the value. An older anchor
// makes the value stale and the statement missing. No anchor makes the
// statement missing, never a zero. The open-items step stays open because its
// read does not exist yet.

import 'package:contour/app/close_gateway.dart';
import 'package:contour/core/dates.dart';
import 'package:contour/domain/month_close/month_close.dart';
import 'package:flutter_test/flutter_test.dart';

final LocalDate november = LocalDate(2026, 11, 1);

CloseCoverage coverage({
  List<CloseAccountRead> accounts = const <CloseAccountRead>[],
  int inboxCount = 0,
  bool saved = false,
  Set<CloseStepKind> skipped = const <CloseStepKind>{},
}) =>
    CloseCoverage(
      month: november,
      accounts: accounts,
      inboxCount: inboxCount,
      saved: saved,
      skipped: skipped,
    );

void main() {
  test('an anchor in the month covers the statement and the value', () {
    final value = coverage(
      accounts: <CloseAccountRead>[
        CloseAccountRead(
          name: 'Checking',
          newestAnchor: LocalDate(2026, 11, 30),
        ),
      ],
    );
    expect(value.statementsMissing, isEmpty);
    expect(value.staleValues, isEmpty);
  });

  test('an older anchor makes the statement missing and the value stale', () {
    final value = coverage(
      accounts: <CloseAccountRead>[
        CloseAccountRead(name: 'Pension', newestAnchor: LocalDate(2026, 7, 31)),
      ],
    );
    expect(value.statementsMissing, <String>['Pension']);
    expect(value.staleValues, <String>['Pension']);
  });

  test('no anchor makes the statement missing, never a zero value', () {
    final value = coverage(
      accounts: const <CloseAccountRead>[CloseAccountRead(name: 'Visa card')],
    );
    expect(value.statementsMissing, <String>['Visa card']);
    expect(value.staleValues, isEmpty);
  });

  test('the plan keeps the open-items step open without a read', () {
    final value = planClose(
      coverage(
        accounts: <CloseAccountRead>[
          CloseAccountRead(
            name: 'Checking',
            newestAnchor: LocalDate(2026, 11, 30),
          ),
        ],
      ),
    );

    expect(value.steps[0].done, isTrue);
    expect(value.steps[1].done, isTrue);
    expect(value.steps[2].done, isTrue);
    expect(value.steps[3].done, isFalse);
    expect(value.steps[3].count, isNull);
    expect(value.currentIndex, 3);
    expect(value.canSave, isFalse);
    expect(value.isClosed, isFalse);
  });

  test('a skipped open-items step allows the save step', () {
    final value = planClose(
      coverage(
        accounts: <CloseAccountRead>[
          CloseAccountRead(
            name: 'Checking',
            newestAnchor: LocalDate(2026, 11, 30),
          ),
        ],
        skipped: <CloseStepKind>{CloseStepKind.openItems},
      ),
    );

    expect(value.currentIndex, 4);
    expect(value.canSave, isTrue);
    expect(value.isClosed, isFalse);
  });

  test('an Inbox item keeps the Inbox step open', () {
    final value = planClose(coverage(inboxCount: 3));
    expect(value.steps[1].done, isFalse);
    expect(value.steps[1].count, 3);
    expect(value.currentIndex, 1);
  });

  test('the progress payload keeps the skipped steps', () {
    final json = skippedJson(<CloseStepKind>{
      CloseStepKind.inbox,
      CloseStepKind.openItems,
    });
    expect(json, '{"skipped":["inbox","openItems"]}');
    expect(
      skippedSteps(json),
      <CloseStepKind>{CloseStepKind.inbox, CloseStepKind.openItems},
    );
  });

  test('an empty or unknown payload has no skipped steps', () {
    expect(skippedSteps(null), isEmpty);
    expect(skippedSteps(''), isEmpty);
    expect(skippedSteps('[]'), isEmpty);
    expect(skippedSteps('{"skipped":["nope"]}'), isEmpty);
  });

  test('the month key is the stored YYYY-MM', () {
    expect(monthKey(november), '2026-11');
  });
}
