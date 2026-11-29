// X41e (SPEC 6.6; SCREENS X41e): one vehicle.
//
// The screen shows the estimated value, the estimate chart, the value facts
// with the loan row Missing and the depreciation rule. Update value opens X41b
// and restarts the estimate.

import 'package:contour/core/dates.dart';
import 'package:contour/design/design.dart';
import 'package:contour/features/accounts/account_detail_models.dart';
import 'package:contour/features/accounts/x41e_car.dart';
import 'package:contour/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

VehicleDetailView _view({bool rule = true}) => VehicleDetailView(
      id: 'v',
      name: 'Car',
      currencyCode: 'USD',
      includeInNetWorth: true,
      anchorValueMinor: 1250000,
      anchorDate: LocalDate(2026, 5, 20),
      valueMinor: 1200000,
      annualRateText: rule ? '0.10' : null,
    );

final class FakeVehicleGateway implements AccountDetailGateway {
  FakeVehicleGateway(this.current);

  VehicleDetailView? current;
  int setValueCalls = 0;
  int? lastValueMinor;
  LocalDate? lastDate;

  @override
  Future<AccountDetailView?> load(String accountId) async => null;

  @override
  Future<RetirementDetailView?> loadRetirement(String accountId) async => null;

  @override
  Future<DepositDetailView?> loadDeposit(String accountId) async => null;

  @override
  Future<VehicleDetailView?> loadVehicle(String accountId) async => current;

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
  FakeVehicleGateway gateway,
) async {
  await tester.binding.setSurfaceSize(const Size(600, 3400));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    _wrap(
      X41eCar(
        gateway: gateway,
        accountId: 'v',
        onBack: () {},
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the estimate, the chart, the facts and the rule are shown',
      (tester) async {
    await _pump(tester, FakeVehicleGateway(_view()));

    expect(find.text('Car'), findsOneWidget);
    expect(find.text('12,000'), findsOneWidget);
    expect(find.text('Est.'), findsOneWidget);
    expect(find.text(r'−10% a year'), findsWidgets);
    expect(find.text('Vehicle · USD'), findsOneWidget);
    expect(find.text('Value and loan'), findsOneWidget);
    expect(find.text('Value'), findsOneWidget);
    expect(find.text('Loan left'), findsOneWidget);
    expect(find.text('No loan is linked to this vehicle.'), findsOneWidget);
    expect(find.text('Missing'), findsOneWidget);
    expect(find.text('Difference'), findsNothing);
    expect(find.text('Depreciation'), findsOneWidget);
    expect(find.text('Update value'), findsOneWidget);
    expect(find.text('From a valuation'), findsOneWidget);
    expect(
      find.text('Solid dot: the last valuation. '
          'Dashed: the estimate from your rule.'),
      findsOneWidget,
    );
  });

  testWidgets('a car without a rule has no estimate and no chart',
      (tester) async {
    await _pump(tester, FakeVehicleGateway(_view(rule: false)));

    expect(find.text('12,000'), findsWidgets);
    expect(find.text('Est.'), findsNothing);
    expect(find.text('Value and loan'), findsNothing);
    expect(find.text('Value'), findsOneWidget);
    expect(find.text('Last valuation 20 May 2026'), findsOneWidget);
    expect(
      find.text('No rule yet. The value is the last valuation.'),
      findsOneWidget,
    );
  });

  testWidgets('Update value saves a real value from the anchor date',
      (tester) async {
    final gateway = FakeVehicleGateway(_view());
    await _pump(tester, gateway);

    await tester.ensureVisible(find.text('Update value'));
    await tester.tap(find.text('Update value'));
    await tester.pumpAndSettle();
    expect(find.text('Save value'), findsOneWidget);
    await tester.tap(find.text('Save value'));
    await tester.pumpAndSettle();

    expect(gateway.setValueCalls, 1);
    expect(gateway.lastValueMinor, 1200000);
    expect(gateway.lastDate, LocalDate(2026, 5, 20));
  });

  testWidgets('an unavailable car says so', (tester) async {
    await _pump(tester, FakeVehicleGateway(null));

    expect(
      find.text('This account is not available in this build.'),
      findsOneWidget,
    );
  });
}
