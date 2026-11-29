// X41d (SPEC 4.4; SCREENS X41d): cash and bank.
//
// The Appendix A figures: cash $21,450, due $2,415, available $19,035, the
// lowest $4,035 on 30 Oct and the income on 1 Nov. Missing is never zero.

import 'package:contour/core/money.dart';
import 'package:contour/design/design.dart';
import 'package:contour/domain/forecast/cash_forecast.dart';
import 'package:contour/features/plan/cash_flow_models.dart';
import 'package:contour/features/plan/x41d_cash_bank.dart';
import 'package:contour/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_cash_flow_gateway.dart';

final class FakeGateway implements CashFlowGateway {
  FakeGateway(this.all);

  final CashAccountsView? all;

  @override
  Future<CashFlowView?> load({String? accountId}) async => null;

  @override
  Future<CashAccountsView?> loadAll() async => all;
}

Widget _wrap(Widget child) => MaterialApp(
      theme: AppTheme.dark(),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: SectionScope(section: Section.wealth, child: child),
    );

Future<void> _pump(WidgetTester tester, CashAccountsView? view) async {
  await tester.binding.setSurfaceSize(const Size(600, 3600));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    _wrap(
      X41dCashBank(
        gateway: FakeGateway(view),
        onBack: () {},
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the hero, available, chart, facts and accounts are shown',
      (tester) async {
    await _pump(tester, cashAccountsGoldenView());

    expect(find.text('Cash and bank'), findsOneWidget);
    expect(find.text('Cash you can use · USD'), findsOneWidget);
    expect(find.text('CASH AND BANK'), findsOneWidget);
    expect(find.text('21,450'), findsOneWidget);
    expect(find.text('2'), findsWidgets);
    expect(find.text('ACCOUNTS'), findsOneWidget);
    expect(find.text('Available until 1 Nov'), findsOneWidget);
    expect(
      find.text(r'$21,450 less $2,415 due before 1 Nov'),
      findsOneWidget,
    );
    expect(find.text(r'$19,035'), findsOneWidget);
    expect(find.text('Until your next income'), findsOneWidget);
    expect(find.text('1 Nov'), findsWidgets);
    expect(find.text('Lowest expected'), findsOneWidget);
    expect(find.text('Checking · 30 Oct'), findsOneWidget);
    expect(find.text('Due before 1 Nov'), findsOneWidget);
    expect(find.text('5 payments'), findsOneWidget);
    expect(find.text('Next income'), findsOneWidget);
    expect(find.text(r'+$8,200'), findsOneWidget);
    expect(find.text('Accounts'), findsOneWidget);
    expect(find.text('Checking'), findsWidgets);
    expect(find.text('Savings'), findsWidgets);
    expect(find.text('5 payments due'), findsOneWidget);
  });

  testWidgets('a Missing balance says so and never shows zero', (tester) async {
    final view = cashAccountsGoldenView();
    final missing = CashAccountsView(
      currencyCode: view.currencyCode,
      today: view.today,
      horizonEnd: view.horizonEnd,
      nextIncomeDate: view.nextIncomeDate,
      accounts: <CashFlowView>[
        CashFlowView(
          accountId: 'a',
          accountName: 'Checking',
          currencyCode: 'USD',
          today: view.today,
          horizonEnd: view.horizonEnd,
          dueEnd: view.accounts.first.dueEnd,
          forecast: projectCashFlow(
            opening: null,
            events: const <CashEvent>[],
            from: view.today,
            to: view.horizonEnd,
            currency: Currency.usd,
          ),
          payments: view.accounts.first.payments,
        ),
      ],
    );
    await _pump(tester, missing);

    expect(find.text('Missing'), findsWidgets);
    expect(
      find.text('No balance is recorded for these accounts.'),
      findsOneWidget,
    );
  });

  testWidgets('no cash account says so', (tester) async {
    await _pump(tester, null);

    expect(find.text('No cash account is recorded.'), findsOneWidget);
  });
}
