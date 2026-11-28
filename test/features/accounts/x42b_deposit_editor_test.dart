// X42b (SPEC 6.6; SCREENS X42bAddDeposit): the term deposit form.
//
// The form previews the P4-01 projection, blocks Save while a required field
// is missing or invalid, and writes one deposit command.

import 'package:contour/core/dates.dart';
import 'package:contour/design/design.dart';
import 'package:contour/domain/values/value_projection.dart';
import 'package:contour/features/accounts/account_date_sheet.dart';
import 'package:contour/features/accounts/account_models.dart';
import 'package:contour/features/accounts/deposit_setup_controller.dart';
import 'package:contour/features/accounts/x42b_deposit_editor.dart';
import 'package:contour/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final class FakeDepositGateway implements DepositGateway {
  DepositSetup? last;
  int calls = 0;
  Object? failure;

  @override
  Future<AccountSummary> createDeposit(DepositSetup setup) async {
    calls += 1;
    last = setup;
    final failure = this.failure;
    if (failure != null) {
      throw failure;
    }
    return AccountSummary(
      id: 'deposit-1',
      name: setup.name,
      kind: AccountKind.deposit,
      currencyCode: setup.currencyCode,
      balanceMinor: setup.amountMinor,
    );
  }
}

Widget _wrap(Widget child) => MaterialApp(
      theme: AppTheme.dark(),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: SectionScope(section: Section.wealth, child: child),
    );

class _Harness {
  _Harness({this.controller});

  DepositSetupController? controller;
  late final FakeDepositGateway gateway = FakeDepositGateway();
  AccountSummary? saved;
  int closed = 0;

  Widget build() => _wrap(
        X42bDepositEditor(
          gateway: gateway,
          today: LocalDate(2026, 10, 13),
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

Future<void> _enterAmount(WidgetTester tester, String digits) async {
  for (final digit in digits.split('')) {
    await tester.tap(find.text(digit).last);
    await tester.pump();
  }
}

DepositSetupController _filled({
  String amount = '10000',
  String rate = '4.1',
  required LocalDate today,
  LocalDate? start,
  LocalDate? maturity,
  DepositGateway? gateway,
}) {
  final controller = DepositSetupController(
    gateway: gateway ?? FakeDepositGateway(),
    today: today,
  )
    ..setName('12-month deposit')
    ..setRate(rate);
  if (start != null) {
    controller.setStart(start);
  }
  if (maturity != null) {
    controller.setMaturity(maturity);
  }
  for (final key in amount.split('')) {
    controller.pressKey(key);
  }
  return controller;
}

void main() {
  testWidgets('the fresh form shows Missing, Not set and a disabled Save',
      (tester) async {
    await _pump(tester, _Harness());

    expect(find.text('Missing'), findsOneWidget);
    expect(find.text('Amount'), findsOneWidget);
    expect(find.text('Not set'), findsOneWidget);
    expect(find.text('Value today'), findsNothing);
    final save = tester.widget<AppButton>(
      find.widgetWithText(AppButton, 'Save deposit'),
    );
    expect(save.onPressed, isNull);
  });

  testWidgets('the preview shows the projection at today and at maturity',
      (tester) async {
    final controller = _filled(
      today: LocalDate(2026, 10, 13),
      start: LocalDate(2026, 2, 12),
      maturity: LocalDate(2026, 11, 12),
    );
    addTearDown(controller.dispose);
    await _pump(tester, _Harness(controller: controller));

    expect(find.text(r'$10,277.78 Est.'), findsOneWidget);
    expect(find.text(r'+$277.78 Est.'), findsOneWidget);
    expect(find.textContaining(r'$10,311.74 Est.'), findsOneWidget);
    expect(
      find.text('The app updates the value every day from the rate.'),
      findsOneWidget,
    );
  });

  testWidgets('a missing maturity blocks Save, then the form saves once',
      (tester) async {
    final harness = _Harness();
    await _pump(tester, harness);

    await _enterAmount(tester, '10000');
    await tester.enterText(find.byType(TextField).at(0), '12-month deposit');
    await tester.enterText(find.byType(TextField).at(1), '4.1');
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<AppButton>(find.widgetWithText(AppButton, 'Save deposit'))
          .onPressed,
      isNull,
      reason: 'The maturity date is required',
    );

    await tester.ensureVisible(find.text('Matures'));
    await tester.tap(find.text('Matures'));
    await tester.pumpAndSettle();
    final fields = find.descendant(
      of: find.byType(AccountDateSheet),
      matching: find.byType(TextField),
    );
    await tester.enterText(fields.at(0), '12');
    await tester.enterText(fields.at(1), '11');
    await tester.enterText(fields.at(2), '2026');
    await tester.tap(find.text('Use date'));
    await tester.pumpAndSettle();

    final save = find.widgetWithText(AppButton, 'Save deposit');
    expect(tester.widget<AppButton>(save).onPressed, isNotNull);
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(harness.gateway.calls, 1);
    final setup = harness.gateway.last!;
    expect(setup.name, '12-month deposit');
    expect(setup.amountMinor, 1000000);
    expect(setup.annualRate.toString(), '0.041');
    expect(setup.compounding, Compounding.monthly);
    expect(setup.start, LocalDate(2026, 10, 13));
    expect(setup.maturity, LocalDate(2026, 11, 12));
    expect(setup.countsAsCash, isFalse);
    expect(harness.saved, isNotNull);
  });

  testWidgets('a maturity on or before the start keeps Save blocked',
      (tester) async {
    final controller = _filled(
      today: LocalDate(2026, 10, 13),
      start: LocalDate(2026, 11, 12),
      maturity: LocalDate(2026, 11, 12),
    );
    addTearDown(controller.dispose);
    await _pump(tester, _Harness(controller: controller));

    expect(
      find.text('The maturity date must be after the start date.'),
      findsOneWidget,
    );
    expect(
      tester
          .widget<AppButton>(find.widgetWithText(AppButton, 'Save deposit'))
          .onPressed,
      isNull,
    );
    expect(controller.maturityInvalid, isTrue);
    expect(controller.canSave, isFalse);
  });

  testWidgets('a rate that is not a number explains the field', (tester) async {
    final harness = _Harness();
    await _pump(tester, harness);

    await tester.enterText(find.byType(TextField).at(1), 'abc');
    await tester.pumpAndSettle();

    expect(find.text('Enter the rate as a number.'), findsOneWidget);
    expect(
      tester
          .widget<AppButton>(find.widgetWithText(AppButton, 'Save deposit'))
          .onPressed,
      isNull,
    );
  });

  testWidgets('a start after today keeps the preview Missing', (tester) async {
    final controller = _filled(
      today: LocalDate(2026, 10, 13),
      start: LocalDate(2026, 11, 1),
      maturity: LocalDate(2027, 11, 1),
    );
    addTearDown(controller.dispose);
    await _pump(tester, _Harness(controller: controller));

    expect(find.text('Value today'), findsNothing);
    expect(controller.preview.valueToday, isNull);
    expect(controller.annualRate!.toString(), '0.041');
  });

  testWidgets('a failed save keeps every entry and names the reason',
      (tester) async {
    final harness = _Harness();
    harness.gateway.failure = const AccountsError(AccountsErrorCode.notWired);
    final controller = _filled(
      today: LocalDate(2026, 10, 13),
      start: LocalDate(2026, 2, 12),
      maturity: LocalDate(2026, 11, 12),
      gateway: harness.gateway,
    );
    addTearDown(controller.dispose);
    harness.controller = controller;
    await _pump(tester, harness);

    final save = find.widgetWithText(AppButton, 'Save deposit');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(
      find.text('Account setup is not connected in this build.'),
      findsOneWidget,
    );
    expect(find.text('12-month deposit'), findsOneWidget);
    expect(find.text('4.1'), findsOneWidget);
    expect(harness.gateway.calls, 1);
    expect(harness.saved, isNull);
  });

  testWidgets('Close writes nothing', (tester) async {
    final harness = _Harness();
    await _pump(tester, harness);
    await _enterAmount(tester, '500');
    await tester.tap(find.byType(AppIconButton).first);
    await tester.pumpAndSettle();

    expect(harness.closed, 1);
    expect(harness.gateway.calls, 0);
  });
}
