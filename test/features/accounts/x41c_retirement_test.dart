// X41c (SPEC 6.6; SCREENS X41c): one retirement account.
//
// The screen shows the estimated value, the statement dot and the dashed
// estimate, the two parts of the change and the rule. Update value opens X41b.

import 'package:contour/core/dates.dart';
import 'package:contour/design/design.dart';
import 'package:contour/features/accounts/account_detail_models.dart';
import 'package:contour/features/accounts/x41c_retirement.dart';
import 'package:contour/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

RetirementDetailView _view({bool estimate = true}) => RetirementDetailView(
      id: 'p',
      name: 'Workplace pension',
      currencyCode: 'USD',
      includeInNetWorth: true,
      statementValueMinor: 2270000,
      statementDate: LocalDate(2026, 7, 31),
      valueMinor: estimate ? 2393719 : 2270000,
      contributedMinor: estimate ? 100000 : null,
      grownMinor: estimate ? 23719 : null,
      monthlyContributionMinor: estimate ? 50000 : null,
      annualRateText: estimate ? '0.05' : null,
    );

final class FakeRetirementGateway implements AccountDetailGateway {
  FakeRetirementGateway(this.current);

  RetirementDetailView? current;
  int setValueCalls = 0;
  int? lastValueMinor;

  @override
  Future<AccountDetailView?> load(String accountId) async => null;

  @override
  Future<RetirementDetailView?> loadRetirement(String accountId) async =>
      current;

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
  FakeRetirementGateway gateway,
) async {
  await tester.binding.setSurfaceSize(const Size(600, 4200));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    _wrap(
      X41cRetirement(
        gateway: gateway,
        accountId: 'p',
        onBack: () {},
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the estimate, its parts and the rule are shown', (tester) async {
    await _pump(tester, FakeRetirementGateway(_view()));

    expect(find.text('Workplace pension'), findsWidgets);
    expect(find.text('23,937'), findsOneWidget);
    expect(find.text('Est.'), findsWidgets);
    expect(find.text('Estimate'), findsOneWidget);
    expect(
      find.text(
        'Solid dot: the last statement. Dashed: the estimate from your rule.',
      ),
      findsOneWidget,
    );
    expect(find.text('Last statement'), findsOneWidget);
    expect(find.text('Added since'), findsOneWidget);
    expect(find.text('Growth'), findsWidgets);
    expect(find.textContaining(r'$500'), findsOneWidget);
    expect(find.textContaining('5% a year'), findsOneWidget);
  });

  testWidgets('a pension without a rule shows the factual line',
      (tester) async {
    await _pump(tester, FakeRetirementGateway(_view(estimate: false)));

    expect(find.text('Estimate'), findsNothing);
    expect(
      find.text(
        'No rule yet. Add a monthly contribution and a rate to estimate the value.',
      ),
      findsOneWidget,
    );
    expect(find.text('Added since'), findsNothing);
  });

  testWidgets('Update value saves a real value', (tester) async {
    final gateway = FakeRetirementGateway(_view());
    await _pump(tester, gateway);

    await tester.ensureVisible(find.text('Update value'));
    await tester.tap(find.text('Update value'));
    await tester.pumpAndSettle();
    expect(find.text('Save value'), findsOneWidget);
    await tester.tap(find.text('Save value'));
    await tester.pumpAndSettle();

    expect(gateway.setValueCalls, 1);
    expect(gateway.lastValueMinor, 2393719);
  });

  testWidgets('an unavailable pension says so', (tester) async {
    await _pump(tester, FakeRetirementGateway(null));

    expect(
      find.text('This account is not available in this build.'),
      findsOneWidget,
    );
  });
}
