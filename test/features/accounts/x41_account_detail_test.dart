// X41 (SPEC 6.6; SCREENS X41): one account.
//
// The screen shows the value, the recorded balances, the two switches and the
// newest postings. Update value opens X41b; Cancel keeps the old value.

import 'package:contour/core/dates.dart';
import 'package:contour/design/design.dart';
import 'package:contour/features/accounts/account_detail_models.dart';
import 'package:contour/features/accounts/account_models.dart';
import 'package:contour/features/accounts/x41_account_detail.dart';
import 'package:contour/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

AccountDetailView _view({
  int? value = 644360,
  LocalDate? valueDate,
  bool cash = true,
  bool netWorth = true,
}) =>
    AccountDetailView(
      id: 'a',
      name: 'Checking',
      kind: AccountKind.bank,
      currencyCode: 'USD',
      revision: 1,
      countsAsCash: cash,
      includeInNetWorth: netWorth,
      institution: 'First Bank',
      valueMinor: value,
      valueDate: valueDate ?? LocalDate(2026, 10, 13),
      series: <AccountBalancePoint>[
        AccountBalancePoint(
          date: LocalDate(2026, 10, 13),
          amountMinor: 645000,
        ),
        AccountBalancePoint(
          date: LocalDate(2026, 10, 14),
          amountMinor: 644360,
        ),
      ],
      recent: <AccountRecentPayment>[
        AccountRecentPayment(
          id: 'p1',
          date: LocalDate(2026, 10, 14),
          amountMinor: -640,
          currencyCode: 'USD',
          kind: 'expense',
          merchantName: 'Starbucks',
        ),
      ],
    );

final class FakeDetailGateway implements AccountDetailGateway {
  FakeDetailGateway(this.current);

  AccountDetailView? current;
  int setValueCalls = 0;
  int? lastValueMinor;
  LocalDate? lastDate;
  int cashCalls = 0;
  int netWorthCalls = 0;
  Object? failure;

  @override
  Future<AccountDetailView?> load(String accountId) async => current;

  @override
  Future<RetirementDetailView?> loadRetirement(String accountId) async => null;

  @override
  Future<DepositDetailView?> loadDeposit(String accountId) async => null;

  @override
  Future<VehicleDetailView?> loadVehicle(String accountId) async => null;

  @override
  Future<void> setValue({
    required String accountId,
    required int valueMinor,
    required LocalDate date,
  }) async {
    setValueCalls += 1;
    lastValueMinor = valueMinor;
    lastDate = date;
    final failure = this.failure;
    if (failure != null) {
      throw failure;
    }
    final view = current!;
    current = AccountDetailView(
      id: view.id,
      name: view.name,
      kind: view.kind,
      currencyCode: view.currencyCode,
      revision: view.revision + 1,
      countsAsCash: view.countsAsCash,
      includeInNetWorth: view.includeInNetWorth,
      series: view.series,
      recent: view.recent,
      institution: view.institution,
      valueMinor: valueMinor,
      valueDate: date,
    );
  }

  @override
  Future<void> setCountsAsCash(String accountId, bool value) async {
    cashCalls += 1;
    final view = current!;
    current = AccountDetailView(
      id: view.id,
      name: view.name,
      kind: view.kind,
      currencyCode: view.currencyCode,
      revision: view.revision + 1,
      countsAsCash: value,
      includeInNetWorth: view.includeInNetWorth,
      series: view.series,
      recent: view.recent,
      institution: view.institution,
      valueMinor: view.valueMinor,
      valueDate: view.valueDate,
    );
  }

  @override
  Future<void> setIncludeInNetWorth(String accountId, bool value) async {
    netWorthCalls += 1;
  }
}

Widget _wrap(Widget child) => MaterialApp(
      theme: AppTheme.dark(),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: SectionScope(section: Section.wealth, child: child),
    );

class _Harness {
  _Harness(this.gateway);

  final FakeDetailGateway gateway;
  int backs = 0;

  Widget build() => _wrap(
        X41AccountDetail(
          gateway: gateway,
          accountId: 'a',
          today: LocalDate(2026, 10, 14),
          onBack: () => backs += 1,
        ),
      );
}

Future<void> _pump(WidgetTester tester, _Harness harness) async {
  await tester.binding.setSurfaceSize(const Size(600, 2400));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(harness.build());
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the screen shows the value, the chart, the switches and Recent',
      (tester) async {
    final harness = _Harness(FakeDetailGateway(_view()));
    await _pump(tester, harness);

    expect(find.text('Checking'), findsOneWidget);
    expect(find.text('6,443'), findsWidgets);
    expect(find.text('Last 30 days'), findsOneWidget);
    expect(find.text('Recent'), findsOneWidget);
    expect(find.text('Starbucks'), findsOneWidget);
    expect(find.text('Counts as cash you can use'), findsOneWidget);
    expect(find.text('Include in net worth'), findsOneWidget);
  });

  testWidgets('a Missing value shows Missing, never zero', (tester) async {
    final harness = _Harness(FakeDetailGateway(_view(value: null)));
    await _pump(tester, harness);

    expect(find.text('Missing'), findsOneWidget);
    expect(find.text(r'$0.00'), findsNothing);
  });

  testWidgets('a switch writes only its own flag', (tester) async {
    final harness = _Harness(FakeDetailGateway(_view()));
    await _pump(tester, harness);

    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();

    expect(harness.gateway.cashCalls, 1);
    expect(harness.gateway.netWorthCalls, 0);
    expect(find.text('Off: not counted as cash'), findsOneWidget);
  });

  testWidgets('Update value saves a new real value and date', (tester) async {
    final harness = _Harness(FakeDetailGateway(_view()));
    await _pump(tester, harness);

    await tester.ensureVisible(find.text('Update value'));
    await tester.tap(find.text('Update value'));
    await tester.pumpAndSettle();
    expect(find.text('Save value'), findsOneWidget);

    for (var i = 0; i < 7; i++) {
      await tester.tap(find.text('Delete'));
      await tester.pump();
    }
    await tester.tap(find.text('6'));
    await tester.tap(find.text('5'));
    await tester.tap(find.text('0'));
    await tester.tap(find.text('0'));
    await tester.pump();
    await tester.tap(find.text('Save value'));
    await tester.pumpAndSettle();

    expect(harness.gateway.setValueCalls, 1);
    expect(harness.gateway.lastValueMinor, 650000);
    expect(harness.gateway.lastDate, LocalDate(2026, 10, 13));
  });

  testWidgets('Cancel keeps the old value and writes nothing', (tester) async {
    final harness = _Harness(FakeDetailGateway(_view()));
    await _pump(tester, harness);

    await tester.ensureVisible(find.text('Update value'));
    await tester.tap(find.text('Update value'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(harness.gateway.setValueCalls, 0);
    expect(find.text('6,443'), findsWidgets);
  });

  testWidgets('an unavailable account says so and Back returns',
      (tester) async {
    final harness = _Harness(FakeDetailGateway(null));
    await _pump(tester, harness);

    expect(
      find.text('This account is not available in this build.'),
      findsOneWidget,
    );
    await tester.tap(find.byType(AppIconButton).first);
    expect(harness.backs, 1);
  });
}
