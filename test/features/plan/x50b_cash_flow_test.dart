// X50b (SPEC 4.8; SCREENS X50b): the cash flow screen.
//
// The Appendix A values: Checking $6,450, five payments totalling $2,415, the
// lowest $4,035 on 30 Oct and income on 1 Nov. A Missing balance is never
// zero.

import 'package:contour/core/dates.dart';
import 'package:contour/core/money.dart';
import 'package:contour/design/design.dart';
import 'package:contour/domain/forecast/cash_forecast.dart';
import 'package:contour/domain/periods/period_math.dart';
import 'package:contour/features/plan/cash_flow_models.dart';
import 'package:contour/features/plan/x50b_cash_flow.dart';
import 'package:contour/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const Currency _usd = Currency.usd;

Money _dollars(int whole) => Money.fromMinor(whole * 100, _usd);

CashEvent _event(
  int month,
  int day,
  int whole, {
  String name = 'Event',
  String kind = 'bill',
}) =>
    CashEvent(
      date: LocalDate(2026, month, day),
      name: name,
      amount: _dollars(-whole),
      kind: kind,
    );

CashFlowView _view({bool missing = false, bool income = true, int others = 1}) {
  final from = LocalDate(2026, 10, 13);
  final to = income ? LocalDate(2026, 11, 1) : LocalDate(2026, 11, 12);
  final events = <CashEvent>[
    _event(10, 20, 45, name: 'Phone'),
    _event(10, 22, 1240, name: 'Visa card'),
    _event(10, 25, 500, name: 'VTI', kind: 'investment'),
    _event(10, 28, 210, name: 'Health insurance', kind: 'premium'),
    _event(10, 30, 420, name: 'Car loan', kind: 'emi'),
    if (income)
      CashEvent(
        date: to,
        name: 'Salary',
        amount: _dollars(8200),
        kind: 'income',
      ),
  ];
  final forecast = projectCashFlow(
    opening: missing ? null : _dollars(6450),
    events: events,
    from: from,
    to: to,
    currency: _usd,
  );
  return CashFlowView(
    accountId: 'a',
    accountName: 'Checking',
    currencyCode: 'USD',
    today: from,
    horizonEnd: to,
    dueEnd: addDays(to, -1),
    forecast: forecast,
    payments: <CashEvent>[
      for (final event in events)
        if (event.amount!.isNegative) event,
    ],
    nextIncomeDate: income ? to : null,
    otherAccountEvents: others,
  );
}

final class FakeCashFlowGateway implements CashFlowGateway {
  FakeCashFlowGateway(this.current);

  CashFlowView? current;

  @override
  Future<CashFlowView?> load({String? accountId}) async => current;

  @override
  Future<CashAccountsView?> loadAll() async => current == null
      ? null
      : CashAccountsView(
          currencyCode: current!.currencyCode,
          today: current!.today,
          horizonEnd: current!.horizonEnd,
          accounts: <CashFlowView>[current!],
        );
}

Widget _wrap(Widget child) => MaterialApp(
      theme: AppTheme.dark(),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: SectionScope(section: Section.plan, child: child),
    );

Future<void> _pump(WidgetTester tester, FakeCashFlowGateway gateway) async {
  await tester.binding.setSurfaceSize(const Size(600, 3600));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    _wrap(
      X50bCashFlow(
        gateway: gateway,
        onBack: () {},
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the lowest, the chart, the payments and the caption are shown',
      (tester) async {
    await _pump(tester, FakeCashFlowGateway(_view()));

    expect(find.text('Cash flow'), findsOneWidget);
    expect(find.text('Checking · USD · until 1 Nov'), findsOneWidget);
    expect(find.text('CHECKING · LOWEST EXPECTED'), findsOneWidget);
    expect(find.text('4,035'), findsOneWidget);
    expect(find.text('On 30 Oct, before income on 1 Nov.'), findsOneWidget);
    expect(find.byType(StepChart), findsOneWidget);
    expect(find.text('Payments before 1 Nov'), findsOneWidget);
    expect(find.text(r'5 · $2,415'), findsOneWidget);
    expect(find.text('Phone'), findsOneWidget);
    expect(find.text('20 Oct · Bill'), findsOneWidget);
    expect(find.text(r'−$1,240'), findsOneWidget);
    expect(find.text('25 Oct · Regular investment'), findsOneWidget);
    expect(find.text('30 Oct · EMI'), findsOneWidget);
    expect(
      find.text(
        'Only payments from Checking are in this chart. '
        '1 event is on other accounts.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('a Missing balance says so and never shows zero', (tester) async {
    await _pump(tester, FakeCashFlowGateway(_view(missing: true)));

    expect(find.text('Missing'), findsWidgets);
    expect(
      find.text('No balance is recorded for this account.'),
      findsOneWidget,
    );
    expect(find.text(r'5 · $2,415'), findsOneWidget);
  });

  testWidgets('without an income the horizon is 30 days', (tester) async {
    await _pump(tester, FakeCashFlowGateway(_view(income: false)));

    expect(find.text('Checking · USD · until 12 Nov'), findsOneWidget);
    expect(
      find.text('Lowest in the next 30 days, on 30 Oct.'),
      findsOneWidget,
    );
    expect(find.text('Payments before 12 Nov'), findsOneWidget);
  });

  testWidgets('without other-account events the caption is one sentence',
      (tester) async {
    await _pump(tester, FakeCashFlowGateway(_view(others: 0)));

    expect(
      find.text('Only payments from Checking are in this chart.'),
      findsOneWidget,
    );
  });

  testWidgets('a vault without a cash account says so', (tester) async {
    await _pump(tester, FakeCashFlowGateway(null));

    expect(
      find.text('No cash account is recorded. Add one to see the cash flow.'),
      findsOneWidget,
    );
  });
}
