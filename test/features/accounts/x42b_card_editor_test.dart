// X42b (SPEC 6.6; SCREENS X48): the credit card form.
//
// The form takes the owed balance, the limit and the statement days, blocks
// Save while a required field is missing or invalid, and writes one card
// command.

import 'package:contour/core/dates.dart';
import 'package:contour/design/design.dart';
import 'package:contour/features/accounts/account_models.dart';
import 'package:contour/features/accounts/card_setup_controller.dart';
import 'package:contour/features/accounts/x42b_card_editor.dart';
import 'package:contour/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final class FakeCardGateway implements CardGateway {
  CardSetup? last;
  int calls = 0;
  Object? failure;

  @override
  Future<AccountSummary> createCard(CardSetup setup) async {
    calls += 1;
    last = setup;
    final failure = this.failure;
    if (failure != null) {
      throw failure;
    }
    return AccountSummary(
      id: 'card-1',
      name: setup.name,
      kind: AccountKind.card,
      currencyCode: setup.currencyCode,
      balanceMinor: -setup.balanceMinor,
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
  CardSetupController? controller;
  late final FakeCardGateway gateway = FakeCardGateway();
  AccountSummary? saved;
  int closed = 0;

  Widget build() => _wrap(
        X42bCardEditor(
          gateway: gateway,
          accounts: _Accounts(),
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

CardSetupController _filled({
  required LocalDate today,
  String balance = '1240',
  String limit = '6000',
  CardGateway? gateway,
}) {
  final controller = CardSetupController(gateway: gateway ?? FakeCardGateway())
    ..setName('Visa')
    ..setLimit(limit)
    ..setStatementDay('12')
    ..setDueDay('22');
  for (final key in balance.split('')) {
    controller.pressKey(key);
  }
  return controller;
}

final _today = LocalDate(2026, 10, 13);

void main() {
  testWidgets('the fresh form shows Missing and a disabled Save',
      (tester) async {
    await _pump(tester, _Harness());

    expect(find.text('Missing'), findsOneWidget);
    expect(find.text('Balance owed'), findsOneWidget);
    expect(
      tester
          .widget<AppButton>(find.widgetWithText(AppButton, 'Save card'))
          .onPressed,
      isNull,
    );
  });

  testWidgets('a filled card saves the limit and the statement days',
      (tester) async {
    final harness = _Harness();
    final controller = _filled(today: _today, gateway: harness.gateway);
    addTearDown(controller.dispose);
    harness.controller = controller;
    await _pump(tester, harness);

    expect(find.text('1,240'), findsWidgets);
    final save = find.widgetWithText(AppButton, 'Save card');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(harness.gateway.calls, 1);
    final card = harness.gateway.last!;
    expect(card.name, 'Visa');
    expect(card.balanceMinor, 124000);
    expect(card.creditLimitMinor, 600000);
    expect(card.statementDay, 12);
    expect(card.dueDay, 22);
    expect(harness.saved, isNotNull);
  });

  testWidgets('a day outside 1 to 31 keeps Save blocked', (tester) async {
    final harness = _Harness();
    final controller = _filled(today: _today)..setDueDay('32');
    addTearDown(controller.dispose);
    harness.controller = controller;
    await _pump(tester, harness);

    expect(find.text('Enter a day from 1 to 31.'), findsOneWidget);
    expect(controller.canSave, isFalse);
    expect(
      tester
          .widget<AppButton>(find.widgetWithText(AppButton, 'Save card'))
          .onPressed,
      isNull,
    );
  });

  testWidgets('an annual fee without a date keeps Save blocked',
      (tester) async {
    final harness = _Harness();
    final controller = _filled(today: _today)..setAnnualFee('95');
    addTearDown(controller.dispose);
    harness.controller = controller;
    await _pump(tester, harness);

    expect(
      find.text('Enter the annual fee and its date together.'),
      findsOneWidget,
    );
    expect(controller.canSave, isFalse);

    controller.setAnnualFeeDate(LocalDate(2026, 1, 15));
    await tester.pumpAndSettle();
    expect(controller.canSave, isTrue);
  });

  testWidgets('a failed save keeps every entry and names the reason',
      (tester) async {
    final harness = _Harness();
    harness.gateway.failure = const AccountsError(AccountsErrorCode.notWired);
    final controller = _filled(today: _today, gateway: harness.gateway);
    addTearDown(controller.dispose);
    harness.controller = controller;
    await _pump(tester, harness);

    final save = find.widgetWithText(AppButton, 'Save card');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(harness.gateway.calls, 1);
    expect(
      find.text('Account setup is not connected in this build.'),
      findsOneWidget,
    );
    expect(find.text('Visa'), findsOneWidget);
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
