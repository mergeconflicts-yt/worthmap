// X42b (SPEC 6.6; SCREENS X47): the loan form.
//
// The form takes the amount left, the EMI, the rate and the rate type, blocks
// Save while a required field is missing or invalid, and writes one loan
// command.

import 'package:contour/design/design.dart';
import 'package:contour/features/accounts/account_models.dart';
import 'package:contour/features/accounts/loan_setup_controller.dart';
import 'package:contour/features/accounts/x42b_loan_editor.dart';
import 'package:contour/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final class FakeLoanGateway implements LoanGateway {
  LoanSetup? last;
  int calls = 0;
  Object? failure;

  @override
  Future<AccountSummary> createLoan(LoanSetup setup) async {
    calls += 1;
    last = setup;
    final failure = this.failure;
    if (failure != null) {
      throw failure;
    }
    return AccountSummary(
      id: 'loan-1',
      name: setup.name,
      kind: AccountKind.loan,
      currencyCode: setup.currencyCode,
      balanceMinor: -setup.amountLeftMinor,
    );
  }
}

final class _Accounts implements AccountsGateway {
  @override
  Future<List<AccountSummary>> listAccounts() async => <AccountSummary>[];

  @override
  Future<AccountSummary> createAccount(AccountSetup setup) async =>
      throw UnimplementedError();
}

Widget _wrap(Widget child) => MaterialApp(
      theme: AppTheme.dark(),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: SectionScope(section: Section.wealth, child: child),
    );

class _Harness {
  LoanSetupController? controller;
  late final FakeLoanGateway gateway = FakeLoanGateway();
  AccountSummary? saved;
  int closed = 0;

  Widget build() => _wrap(
        X42bLoanEditor(
          gateway: gateway,
          accounts: _Accounts(),
          controller: controller,
          onClose: () => closed += 1,
          onSaved: (account) => saved = account,
        ),
      );
}

Future<void> _pump(WidgetTester tester, _Harness harness) async {
  await tester.binding.setSurfaceSize(const Size(600, 3600));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(harness.build());
  await tester.pumpAndSettle();
}

LoanSetupController _filled({
  String amount = '8400',
  String rate = '7',
  LoanGateway? gateway,
}) {
  final controller = LoanSetupController(gateway: gateway ?? FakeLoanGateway())
    ..setName('Car loan')
    ..setEmi('420')
    ..setRate(rate)
    ..setEmiDay('30');
  for (final key in amount.split('')) {
    controller.pressKey(key);
  }
  return controller;
}

void main() {
  testWidgets('the fresh form shows Missing and a disabled Save',
      (tester) async {
    await _pump(tester, _Harness());

    expect(find.text('Missing'), findsOneWidget);
    expect(find.text('Amount left'), findsOneWidget);
    expect(
      tester
          .widget<AppButton>(find.widgetWithText(AppButton, 'Save loan'))
          .onPressed,
      isNull,
    );
  });

  testWidgets('a filled loan saves the rate and the rate type', (tester) async {
    final harness = _Harness();
    final controller = _filled(gateway: harness.gateway);
    addTearDown(controller.dispose);
    harness.controller = controller;
    await _pump(tester, harness);

    expect(find.text('8,400'), findsWidgets);
    expect(
      tester
          .widget<AppButton>(find.widgetWithText(AppButton, 'Save loan'))
          .onPressed,
      isNotNull,
    );
    final save = find.widgetWithText(AppButton, 'Save loan');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(harness.gateway.calls, 1);
    final loan = harness.gateway.last!;
    expect(loan.name, 'Car loan');
    expect(loan.amountLeftMinor, 840000);
    expect(loan.emiMinor, 42000);
    expect(loan.annualRate.toString(), '0.07');
    expect(loan.rateType, LoanRateType.fixed);
    expect(loan.emiDay, 30);
    expect(harness.saved, isNotNull);
  });

  testWidgets('a floating rate is saved as chosen', (tester) async {
    final harness = _Harness();
    final controller = _filled(gateway: harness.gateway);
    addTearDown(controller.dispose);
    harness.controller = controller;
    await _pump(tester, harness);

    await tester.ensureVisible(find.text('Floating'));
    await tester.tap(find.text('Floating'));
    await tester.pumpAndSettle();
    final save = find.widgetWithText(AppButton, 'Save loan');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(harness.gateway.last!.rateType, LoanRateType.floating);
  });

  testWidgets('an EMI day outside 1 to 31 keeps Save blocked', (tester) async {
    final harness = _Harness();
    final controller = _filled(gateway: harness.gateway)..setEmiDay('32');
    addTearDown(controller.dispose);
    harness.controller = controller;
    await _pump(tester, harness);

    expect(find.text('Enter a day from 1 to 31.'), findsOneWidget);
    expect(controller.canSave, isFalse);
  });

  testWidgets('a failed save keeps every entry and names the reason',
      (tester) async {
    final harness = _Harness();
    harness.gateway.failure = const AccountsError(AccountsErrorCode.notWired);
    final controller = _filled(gateway: harness.gateway);
    addTearDown(controller.dispose);
    harness.controller = controller;
    await _pump(tester, harness);

    final save = find.widgetWithText(AppButton, 'Save loan');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(harness.gateway.calls, 1);
    expect(
      find.text('Account setup is not connected in this build.'),
      findsOneWidget,
    );
    expect(find.text('Car loan'), findsOneWidget);
    expect(harness.saved, isNull);
  });

  testWidgets('Close writes nothing', (tester) async {
    final harness = _Harness();
    await _pump(tester, harness);
    await tester.tap(find.byType(AppIconButton).first);
    await tester.pumpAndSettle();

    expect(harness.closed, 1);
    expect(harness.gateway.calls, 0);
  });
}
