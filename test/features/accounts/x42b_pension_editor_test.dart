// X42b (SPEC 6.6; SCREENS X41c): the pension form.
//
// The form takes the statement value and the optional contribution rule,
// blocks Save while a required field is missing or invalid, and writes one
// pension command.

import 'package:contour/core/dates.dart';
import 'package:contour/design/design.dart';
import 'package:contour/features/accounts/account_date_sheet.dart';
import 'package:contour/features/accounts/account_models.dart';
import 'package:contour/features/accounts/pension_setup_controller.dart';
import 'package:contour/features/accounts/x42b_pension_editor.dart';
import 'package:contour/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final class FakePensionGateway implements PensionGateway {
  PensionSetup? last;
  int calls = 0;
  Object? failure;

  @override
  Future<AccountSummary> createPension(PensionSetup setup) async {
    calls += 1;
    last = setup;
    final failure = this.failure;
    if (failure != null) {
      throw failure;
    }
    return AccountSummary(
      id: 'pension-1',
      name: setup.name,
      kind: AccountKind.pension,
      currencyCode: setup.currencyCode,
      balanceMinor: setup.valueMinor,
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

  PensionSetupController? controller;
  late final FakePensionGateway gateway = FakePensionGateway();
  AccountSummary? saved;
  int closed = 0;

  Widget build() => _wrap(
        X42bPensionEditor(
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

PensionSetupController _filled({
  required LocalDate today,
  String value = '22700',
  String contribution = '500',
  String rate = '5',
  LocalDate? statementDate,
  PensionGateway? gateway,
}) {
  final controller = PensionSetupController(
    gateway: gateway ?? FakePensionGateway(),
    today: today,
  )
    ..setName('Workplace pension')
    ..setContribution(contribution)
    ..setRate(rate);
  if (statementDate != null) {
    controller.setStatementDate(statementDate);
  }
  for (final key in value.split('')) {
    controller.pressKey(key);
  }
  return controller;
}

void main() {
  testWidgets('the fresh form shows Missing and a disabled Save',
      (tester) async {
    await _pump(tester, _Harness());

    expect(find.text('Missing'), findsOneWidget);
    expect(find.text('Value today'), findsOneWidget);
    expect(
      tester
          .widget<AppButton>(find.widgetWithText(AppButton, 'Save pension'))
          .onPressed,
      isNull,
    );
  });

  testWidgets('a filled pension saves one rule at the statement day',
      (tester) async {
    final harness = _Harness();
    final controller = _filled(
      today: LocalDate(2026, 10, 13),
      statementDate: LocalDate(2026, 7, 31),
      gateway: harness.gateway,
    );
    addTearDown(controller.dispose);
    harness.controller = controller;
    await _pump(tester, harness);

    expect(find.text('22,700'), findsOneWidget);
    final save = find.widgetWithText(AppButton, 'Save pension');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(harness.gateway.calls, 1);
    final pension = harness.gateway.last!;
    expect(pension.valueMinor, 2270000);
    expect(pension.statementDate, LocalDate(2026, 7, 31));
    expect(pension.contributionMinor, 50000);
    expect(pension.annualRate!.toString(), '0.05');
    expect(pension.hasRule, isTrue);
    expect(harness.saved, isNotNull);
  });

  testWidgets('the user fills the form and saves once', (tester) async {
    final harness = _Harness();
    await _pump(tester, harness);

    for (final digit in <String>['2', '2', '7', '0', '0']) {
      await tester.tap(find.text(digit).last);
      await tester.pump();
    }
    await tester.enterText(find.byType(TextField).at(0), 'Workplace pension');
    await tester.enterText(find.byType(TextField).at(1), '500');
    await tester.enterText(find.byType(TextField).at(2), '250');
    await tester.enterText(find.byType(TextField).at(3), '5');
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Statement date'));
    await tester.tap(find.text('Statement date'));
    await tester.pumpAndSettle();
    final fields = find.descendant(
      of: find.byType(AccountDateSheet),
      matching: find.byType(TextField),
    );
    await tester.enterText(fields.at(0), '31');
    await tester.enterText(fields.at(1), '7');
    await tester.enterText(fields.at(2), '2026');
    await tester.tap(find.text('Use date'));
    await tester.pumpAndSettle();

    final save = find.widgetWithText(AppButton, 'Save pension');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(harness.gateway.calls, 1);
    final setup = harness.gateway.last!;
    expect(setup.name, 'Workplace pension');
    expect(setup.contributionMinor, 50000);
    expect(setup.employerContributionMinor, 25000);
    expect(setup.statementDate, LocalDate(2026, 7, 31));
    expect(harness.saved, isNotNull);
  });

  testWidgets('a contribution without a rate keeps Save blocked',
      (tester) async {
    final controller = _filled(
      today: LocalDate(2026, 10, 13),
      rate: '',
    );
    addTearDown(controller.dispose);
    await _pump(tester, _Harness(controller: controller));

    expect(
      find.text('Enter a rate to estimate the monthly contributions.'),
      findsOneWidget,
    );
    expect(controller.canSave, isFalse);
    expect(
      tester
          .widget<AppButton>(find.widgetWithText(AppButton, 'Save pension'))
          .onPressed,
      isNull,
    );
  });

  testWidgets('a rate that is not a number explains the field', (tester) async {
    final harness = _Harness();
    await _pump(tester, harness);

    await tester.enterText(find.byType(TextField).at(3), 'abc');
    await tester.pumpAndSettle();

    expect(find.text('Enter the rate as a number.'), findsOneWidget);
    expect(
      tester
          .widget<AppButton>(find.widgetWithText(AppButton, 'Save pension'))
          .onPressed,
      isNull,
    );
  });

  testWidgets('a failed save keeps every entry and names the reason',
      (tester) async {
    final harness = _Harness();
    harness.gateway.failure = const AccountsError(AccountsErrorCode.notWired);
    final controller = _filled(
      today: LocalDate(2026, 10, 13),
      statementDate: LocalDate(2026, 7, 31),
      gateway: harness.gateway,
    );
    addTearDown(controller.dispose);
    harness.controller = controller;
    await _pump(tester, harness);

    final save = find.widgetWithText(AppButton, 'Save pension');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(harness.gateway.calls, 1);
    expect(controller.errorCode, AccountsErrorCode.notWired);
    expect(
      find.text('Account setup is not connected in this build.'),
      findsOneWidget,
    );
    expect(find.text('Workplace pension'), findsOneWidget);
    expect(find.text('500'), findsOneWidget);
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
