// X70 and X71 (SPEC 6.9; SCREENS X70, X71; DECISIONS `CLOSED-G10`).
//
// The close lists five steps, a skip is one write, and only the save step
// continues to X71. X71 shows the kept number and saves once.

import 'package:contour/core/dates.dart';
import 'package:contour/core/money.dart';
import 'package:contour/core/percent.dart';
import 'package:contour/design/design.dart';
import 'package:contour/domain/month_close/month_close.dart';
import 'package:contour/features/plan/close_summary.dart';
import 'package:contour/features/plan/x70_close.dart';
import 'package:contour/features/plan/x71_summary.dart';
import 'package:contour/l10n/generated/app_localizations.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final class FakeCloseGateway implements CloseScreenGateway {
  FakeCloseGateway({this.view, this.monthSummary});

  final CloseScreenView? view;
  final MonthSummary? monthSummary;
  final List<CloseStepKind> skipped = <CloseStepKind>[];
  var saves = 0;

  @override
  Future<CloseScreenView?> load() async => view;

  @override
  Future<MonthSummary?> summary() async => monthSummary;

  @override
  Future<void> skip(CloseStepKind kind) async => skipped.add(kind);

  @override
  Future<void> save() async => saves += 1;
}

CloseScreenView _view({bool canSave = false}) {
  final month = LocalDate(2026, 9, 1);
  return CloseScreenView(
    currencyCode: 'USD',
    saved: false,
    plan: planMonthClose(
      month: month,
      statementsMissing: const <String>['Visa card'],
      statementsTotal: 4,
      inboxCount: 12,
      staleValues: const <String>['Pension'],
      openReimbursements: null,
      openTransfers: null,
      saved: false,
      skipped: canSave
          ? const <CloseStepKind>{
              CloseStepKind.statements,
              CloseStepKind.inbox,
              CloseStepKind.valueUpdates,
              CloseStepKind.openItems,
            }
          : const <CloseStepKind>{},
    ),
  );
}

MonthSummary _summary() => MonthSummary(
      month: LocalDate(2026, 9, 1),
      currency: Currency.usd,
      moneyIn: Money.fromMinor(820000, Currency.usd),
      spent: Money.fromMinor(432000, Currency.usd),
      kept: Money.fromMinor(388000, Currency.usd),
      keptPercent: Percent.fromPoints(Decimal.parse('47.3')),
      previousKeptPercent: Percent.fromPoints(Decimal.fromInt(41)),
      trend: <KeptMonth>[
        KeptMonth(
          month: LocalDate(2026, 8, 1),
          kept: Money.fromMinor(336000, Currency.usd),
          moneyIn: Money.fromMinor(820000, Currency.usd),
        ),
        KeptMonth(
          month: LocalDate(2026, 9, 1),
          kept: Money.fromMinor(388000, Currency.usd),
          moneyIn: Money.fromMinor(820000, Currency.usd),
        ),
      ],
      netWorth: Money.fromMinor(18233200, Currency.usd),
      netWorthChange: Money.fromMinor(171000, Currency.usd),
      limit: Money.fromMinor(520000, Currency.usd),
      largestCategory: SummaryCategory(
        name: 'Rent',
        spent: Money.fromMinor(180000, Currency.usd),
      ),
      feesAndInterest: null,
    );

Widget _app(Widget child) => MaterialApp(
      theme: AppTheme.dark(),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: SectionScope(section: Section.plan, child: child),
    );

Future<void> _size(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(600, 2400));
  addTearDown(() => tester.binding.setSurfaceSize(null));
}

void main() {
  testWidgets('X70 lists five steps and skips one', (tester) async {
    await _size(tester);
    final gateway = FakeCloseGateway(view: _view());
    await tester.pumpWidget(
      _app(
        X70Close(
          gateway: gateway,
          onClose: () {},
          onSaved: () {},
          view: _view(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Steps'), findsOneWidget);
    expect(find.text('Step 1 of 5'), findsOneWidget);
    expect(find.textContaining('Import statements'), findsOneWidget);
    expect(find.textContaining('Clear the Inbox'), findsOneWidget);

    await tester.tap(find.text('Skip').first);
    await tester.pumpAndSettle();

    expect(gateway.skipped, <CloseStepKind>[CloseStepKind.statements]);
  });

  testWidgets('X70 opens the screen of each step', (tester) async {
    await _size(tester);
    final opened = <CloseStepKind>[];
    await tester.pumpWidget(
      _app(
        X70Close(
          gateway: FakeCloseGateway(view: _view()),
          onClose: () {},
          onSaved: () {},
          onOpenStep: opened.add,
          view: _view(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.textContaining('Import statements'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Clear the Inbox'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Update values'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Check open items'));
    await tester.pumpAndSettle();

    expect(opened, <CloseStepKind>[
      CloseStepKind.statements,
      CloseStepKind.inbox,
      CloseStepKind.valueUpdates,
    ]);
    final rows = tester.widgetList<SelectRow>(find.byType(SelectRow)).toList();
    expect(rows[0].chevron, isTrue);
    expect(rows[3].chevron, isFalse);
  });

  testWidgets('X70 continues to the summary with steps still open',
      (tester) async {
    await _size(tester);
    var opened = 0;
    await tester.pumpWidget(
      _app(
        X70Close(
          gateway: FakeCloseGateway(view: _view()),
          onClose: () {},
          onSaved: () => opened += 1,
          view: _view(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // CLOSED-G10: a close with a missing statement is still a valid close.
    await tester.tap(find.text('Continue: save the month'));
    await tester.pumpAndSettle();

    expect(opened, 1);
  });

  testWidgets('X70 opens X71 when the steps settle', (tester) async {
    await _size(tester);
    var opened = 0;
    await tester.pumpWidget(
      _app(
        X70Close(
          gateway: FakeCloseGateway(view: _view(canSave: true)),
          onClose: () {},
          onSaved: () => opened += 1,
          view: _view(canSave: true),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Continue: save the month'));
    await tester.pumpAndSettle();

    expect(opened, 1);
  });

  testWidgets('X71 shows the kept number and saves once', (tester) async {
    await _size(tester);
    final gateway = FakeCloseGateway(view: _view(), monthSummary: _summary());
    await tester.pumpWidget(
      _app(
        X71Summary(
          gateway: gateway,
          onClose: () {},
          onSaved: () {},
          view: _summary(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('3,880'), findsWidgets);
    expect(find.textContaining('47.3% of money in'), findsOneWidget);
    expect(find.textContaining('Rent · '), findsOneWidget);

    await tester.tap(find.text('Save and finish'));
    await tester.pumpAndSettle();

    expect(gateway.saves, 1);
    expect(find.textContaining('SEPTEMBER 2026 CLOSED'), findsOneWidget);
  });
}
