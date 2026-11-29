// X41f (SPEC 6.6; SCREENS X41f): one term deposit.
//
// The screen shows the estimated value, the term bar, the parts and the rule.
// Update value opens X41b and restarts the estimate.

import 'package:contour/core/dates.dart';
import 'package:contour/design/design.dart';
import 'package:contour/features/accounts/account_detail_models.dart';
import 'package:contour/features/accounts/x41f_deposit.dart';
import 'package:contour/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

DepositDetailView _view({bool rule = true}) => DepositDetailView(
      id: 'd',
      name: 'Harbor term deposit',
      currencyCode: 'USD',
      includeInNetWorth: true,
      institution: 'Harbor Bank',
      principalMinor: 1000000,
      valueMinor: 1027893,
      start: rule ? LocalDate(2026, 2, 12) : null,
      maturity: rule ? LocalDate(2026, 11, 12) : null,
      valueDate: rule ? LocalDate(2026, 10, 13) : null,
      interestMinor: rule ? 27893 : null,
      maturityValueMinor: rule ? 1031174 : null,
      annualRateText: rule ? '0.041' : null,
      compounding: rule ? 'monthly' : null,
      daysPassed: rule ? 243 : 0,
      termDays: rule ? 273 : 0,
    );

final class FakeDepositGateway implements AccountDetailGateway {
  FakeDepositGateway(this.current);

  DepositDetailView? current;
  int setValueCalls = 0;
  int? lastValueMinor;
  LocalDate? lastDate;

  @override
  Future<AccountDetailView?> load(String accountId) async => null;

  @override
  Future<RetirementDetailView?> loadRetirement(String accountId) async => null;

  @override
  Future<DepositDetailView?> loadDeposit(String accountId) async => current;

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
  }

  @override
  Future<void> setCountsAsCash(String accountId, bool value) async {}

  @override
  Future<void> setIncludeInNetWorth(String accountId, bool value) async {}
}

Widget _wrap(Widget child) => MaterialApp(
      theme: AppTheme.dark(),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: SectionScope(section: Section.wealth, child: child),
    );

Future<void> _pump(
  WidgetTester tester,
  FakeDepositGateway gateway,
) async {
  await tester.binding.setSurfaceSize(const Size(600, 3400));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    _wrap(
      X41fDeposit(
        gateway: gateway,
        accountId: 'd',
        onBack: () {},
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the value, the term bar, the parts and the rule are shown',
      (tester) async {
    await _pump(tester, FakeDepositGateway(_view()));

    expect(find.text('Harbor term deposit'), findsOneWidget);
    expect(find.text('10,278'), findsOneWidget);
    expect(find.text('Term'), findsOneWidget);
    expect(find.text('9 MONTHS'), findsOneWidget);
    expect(find.textContaining('Today · '), findsOneWidget);
    expect(find.text('Put in'), findsOneWidget);
    expect(find.text('Interest so far'), findsOneWidget);
    expect(find.text('At maturity'), findsOneWidget);
    expect(find.text(r'4.1% a year'), findsWidgets);
    expect(find.text('Rate'), findsOneWidget);
    expect(find.text('Fixed'), findsOneWidget);
    expect(find.text('12 Nov 2026'), findsOneWidget);
    expect(find.textContaining('in 30 days'), findsOneWidget);
  });

  testWidgets('a deposit without a rule shows one factual line',
      (tester) async {
    await _pump(tester, FakeDepositGateway(_view(rule: false)));

    expect(find.text('Term'), findsNothing);
    expect(find.text('Put in'), findsOneWidget);
    expect(find.text('Interest so far'), findsNothing);
    expect(
      find.text('No rule yet. The value is the last statement.'),
      findsOneWidget,
    );
  });

  testWidgets('Update value saves a real value', (tester) async {
    final gateway = FakeDepositGateway(_view());
    await _pump(tester, gateway);

    await tester.ensureVisible(find.text('Update value'));
    await tester.tap(find.text('Update value'));
    await tester.pumpAndSettle();
    expect(find.text('Save value'), findsOneWidget);
    await tester.tap(find.text('Save value'));
    await tester.pumpAndSettle();

    expect(gateway.setValueCalls, 1);
    expect(gateway.lastValueMinor, 1027893);
    expect(gateway.lastDate, LocalDate(2026, 10, 13));
  });

  testWidgets('an unavailable deposit says so', (tester) async {
    await _pump(tester, FakeDepositGateway(null));

    expect(
      find.text('This account is not available in this build.'),
      findsOneWidget,
    );
  });
}
