@Tags(<String>['golden'])
library;

import 'package:contour/core/dates.dart';
import 'package:contour/core/money.dart';
import 'package:contour/design/design.dart';
import 'package:contour/features/accounts/account_date_sheet.dart';
import 'package:contour/features/accounts/account_detail_models.dart';
import 'package:contour/features/accounts/account_models.dart';
import 'package:contour/features/accounts/account_picker_sheet.dart';
import 'package:contour/features/accounts/account_setup_controller.dart';
import 'package:contour/features/accounts/card_setup_controller.dart';
import 'package:contour/features/accounts/deposit_setup_controller.dart';
import 'package:contour/features/accounts/loan_setup_controller.dart';
import 'package:contour/features/accounts/pension_setup_controller.dart';
import 'package:contour/features/accounts/precious_metal_setup_controller.dart';
import 'package:contour/features/accounts/vehicle_setup_controller.dart';
import 'package:contour/features/accounts/x41_account_detail.dart';
import 'package:contour/features/accounts/x41b_update_value_sheet.dart';
import 'package:contour/features/accounts/x41c_retirement.dart';
import 'package:contour/features/accounts/x41e_car.dart';
import 'package:contour/features/accounts/x41f_deposit.dart';
import 'package:contour/features/accounts/x42_add_chooser.dart';
import 'package:contour/features/accounts/x42b_account_editor.dart';
import 'package:contour/features/accounts/x42b_card_editor.dart';
import 'package:contour/features/accounts/x42b_deposit_editor.dart';
import 'package:contour/features/accounts/x42b_loan_editor.dart';
import 'package:contour/features/accounts/x42b_pension_editor.dart';
import 'package:contour/features/accounts/x42b_precious_metal_editor.dart';
import 'package:contour/features/accounts/x42b_vehicle_editor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_harness.dart';

final class FakeAccountsGateway implements AccountsGateway {
  @override
  Future<List<AccountSummary>> listAccounts() async => <AccountSummary>[];

  @override
  Future<AccountSummary> createAccount(AccountSetup setup) async =>
      AccountSummary(
        id: 'a',
        name: setup.name,
        kind: setup.kind,
        currencyCode: setup.currencyCode,
        balanceMinor: setup.kind.isLiability
            ? -setup.openingBalanceMinor
            : setup.openingBalanceMinor,
      );
}

AccountSetupController _draft({
  required AccountKind kind,
  required String name,
  required String amount,
}) {
  final controller = AccountSetupController(
    gateway: FakeAccountsGateway(),
    today: LocalDate(2026, 11, 22),
    kind: kind,
  )
    ..setName(name)
    ..setDate(LocalDate(2026, 11, 22));
  for (final key in amount.split('')) {
    controller.pressKey(key);
  }
  return controller;
}

final class _DetailGateway implements AccountDetailGateway {
  _DetailGateway(this.view);

  final AccountDetailView view;

  @override
  Future<AccountDetailView?> load(String accountId) async => view;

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
  }) async {}

  @override
  Future<void> setCountsAsCash(String accountId, bool value) async {}

  @override
  Future<void> setIncludeInNetWorth(String accountId, bool value) async {}
}

AccountDetailView _detailView() => AccountDetailView(
      id: 'a',
      name: 'Checking',
      kind: AccountKind.bank,
      currencyCode: 'USD',
      revision: 1,
      countsAsCash: true,
      includeInNetWorth: true,
      institution: 'First Bank',
      valueMinor: 644360,
      valueDate: LocalDate(2026, 10, 13),
      series: <AccountBalancePoint>[
        AccountBalancePoint(
          date: LocalDate(2026, 9, 14),
          amountMinor: 520000,
        ),
        AccountBalancePoint(
          date: LocalDate(2026, 9, 30),
          amountMinor: 900000,
        ),
        AccountBalancePoint(
          date: LocalDate(2026, 10, 1),
          amountMinor: 640000,
        ),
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
          date: LocalDate(2026, 10, 13),
          amountMinor: -640,
          currencyCode: 'USD',
          kind: 'expense',
          merchantName: 'Starbucks',
        ),
        AccountRecentPayment(
          id: 'p2',
          date: LocalDate(2026, 10, 1),
          amountMinor: 820000,
          currencyCode: 'USD',
          kind: 'income',
          merchantName: 'Acme Inc',
        ),
        AccountRecentPayment(
          id: 'p3',
          date: LocalDate(2026, 10, 1),
          amountMinor: -180000,
          currencyCode: 'USD',
          kind: 'expense',
          merchantName: 'Rent',
        ),
      ],
    );

final class _RetirementGateway implements AccountDetailGateway {
  @override
  Future<AccountDetailView?> load(String accountId) async => null;

  @override
  Future<RetirementDetailView?> loadRetirement(String accountId) async =>
      RetirementDetailView(
        id: 'p',
        name: 'Workplace pension',
        currencyCode: 'USD',
        includeInNetWorth: true,
        statementValueMinor: 2270000,
        statementDate: LocalDate(2026, 7, 31),
        valueMinor: 2393395,
        contributedMinor: 100000,
        grownMinor: 23395,
        monthlyContributionMinor: 50000,
        annualRateText: '0.05',
      );

  @override
  Future<DepositDetailView?> loadDeposit(String accountId) async => null;

  @override
  Future<VehicleDetailView?> loadVehicle(String accountId) async => null;

  @override
  Future<void> setValue({
    required String accountId,
    required int valueMinor,
    required LocalDate date,
  }) async {}

  @override
  Future<void> setCountsAsCash(String accountId, bool value) async {}

  @override
  Future<void> setIncludeInNetWorth(String accountId, bool value) async {}
}

final class _DepositDetailGateway implements AccountDetailGateway {
  @override
  Future<AccountDetailView?> load(String accountId) async => null;

  @override
  Future<RetirementDetailView?> loadRetirement(String accountId) async => null;

  @override
  Future<DepositDetailView?> loadDeposit(String accountId) async =>
      DepositDetailView(
        id: 'd',
        name: 'Harbor term deposit',
        currencyCode: 'USD',
        includeInNetWorth: true,
        institution: 'Harbor Bank',
        principalMinor: 1000000,
        valueMinor: 1027893,
        start: LocalDate(2026, 2, 12),
        maturity: LocalDate(2026, 11, 12),
        valueDate: LocalDate(2026, 10, 13),
        interestMinor: 27893,
        maturityValueMinor: 1031174,
        annualRateText: '0.041',
        compounding: 'monthly',
        daysPassed: 243,
        termDays: 273,
      );

  @override
  Future<VehicleDetailView?> loadVehicle(String accountId) async => null;

  @override
  Future<void> setValue({
    required String accountId,
    required int valueMinor,
    required LocalDate date,
  }) async {}

  @override
  Future<void> setCountsAsCash(String accountId, bool value) async {}

  @override
  Future<void> setIncludeInNetWorth(String accountId, bool value) async {}
}

final class _VehicleDetailGateway implements AccountDetailGateway {
  @override
  Future<AccountDetailView?> load(String accountId) async => null;

  @override
  Future<RetirementDetailView?> loadRetirement(String accountId) async => null;

  @override
  Future<DepositDetailView?> loadDeposit(String accountId) async => null;

  @override
  Future<VehicleDetailView?> loadVehicle(String accountId) async =>
      VehicleDetailView(
        id: 'v',
        name: 'Car',
        currencyCode: 'USD',
        includeInNetWorth: true,
        anchorValueMinor: 1250000,
        anchorDate: LocalDate(2026, 5, 20),
        valueMinor: 1200000,
        annualRateText: '0.10',
      );

  @override
  Future<void> setValue({
    required String accountId,
    required int valueMinor,
    required LocalDate date,
  }) async {}

  @override
  Future<void> setCountsAsCash(String accountId, bool value) async {}

  @override
  Future<void> setIncludeInNetWorth(String accountId, bool value) async {}
}

final class _ChooserGateway implements AccountsGateway {
  @override
  Future<List<AccountSummary>> listAccounts() async => <AccountSummary>[
        const AccountSummary(
          id: 'a',
          name: 'Checking',
          kind: AccountKind.bank,
          currencyCode: 'USD',
          balanceMinor: 645000,
        ),
        const AccountSummary(
          id: 'b',
          name: 'Savings',
          kind: AccountKind.bank,
          currencyCode: 'USD',
          balanceMinor: 1500000,
        ),
        const AccountSummary(
          id: 'c',
          name: 'Visa',
          kind: AccountKind.card,
          currencyCode: 'USD',
          balanceMinor: -124000,
        ),
      ];

  @override
  Future<AccountSummary> createAccount(AccountSetup setup) async =>
      throw UnimplementedError();
}

final class _DepositGateway implements DepositGateway {
  @override
  Future<AccountSummary> createDeposit(DepositSetup setup) async =>
      throw UnimplementedError();
}

DepositSetupController _depositDraft() {
  final controller = DepositSetupController(
    gateway: _DepositGateway(),
    today: LocalDate(2026, 10, 13),
  )
    ..setName('12-month deposit')
    ..setRate('4.1')
    ..setStart(LocalDate(2026, 2, 12))
    ..setMaturity(LocalDate(2026, 11, 12));
  for (final key in '10000'.split('')) {
    controller.pressKey(key);
  }
  return controller;
}

final class _CardGateway implements CardGateway {
  @override
  Future<AccountSummary> createCard(CardSetup setup) async =>
      throw UnimplementedError();
}

CardSetupController _cardDraft() {
  final controller = CardSetupController(gateway: _CardGateway())
    ..setName('Visa')
    ..setLimit('6000')
    ..setStatementDay('12')
    ..setDueDay('22');
  for (final key in '1240'.split('')) {
    controller.pressKey(key);
  }
  return controller;
}

final class _LoanGateway implements LoanGateway {
  @override
  Future<AccountSummary> createLoan(LoanSetup setup) async =>
      throw UnimplementedError();
}

LoanSetupController _loanDraft() {
  final controller = LoanSetupController(gateway: _LoanGateway())
    ..setName('Car loan')
    ..setEmi('420')
    ..setRate('7')
    ..setEmiDay('30')
    ..setOriginal('20000')
    ..setLender('Harbor Bank');
  for (final key in '8400'.split('')) {
    controller.pressKey(key);
  }
  return controller;
}

final class _VehicleGateway implements VehicleGateway {
  @override
  Future<AccountSummary> createVehicle(VehicleSetup setup) async =>
      throw UnimplementedError();
}

VehicleSetupController _vehicleDraft() {
  final controller = VehicleSetupController(gateway: _VehicleGateway())
    ..setName('Car')
    ..setRate('10');
  for (final key in '12000'.split('')) {
    controller.pressKey(key);
  }
  return controller;
}

final class _PreciousMetalGateway implements PreciousMetalGateway {
  @override
  Future<AccountSummary> createPreciousMetal(
    PreciousMetalSetup setup,
  ) async =>
      throw UnimplementedError();
}

PreciousMetalSetupController _metalDraft() {
  return PreciousMetalSetupController(
    gateway: _PreciousMetalGateway(),
    today: LocalDate(2026, 10, 13),
  )
    ..setName('Gold')
    ..setWeight('10')
    ..setPurity('0.999')
    ..setPrice('70');
}

final class _PensionGateway implements PensionGateway {
  @override
  Future<AccountSummary> createPension(PensionSetup setup) async =>
      throw UnimplementedError();
}

PensionSetupController _pensionDraft() {
  final controller = PensionSetupController(
    gateway: _PensionGateway(),
    today: LocalDate(2026, 10, 13),
  )
    ..setName('Workplace pension')
    ..setContribution('500')
    ..setEmployerContribution('250')
    ..setRate('5')
    ..setStatementDate(LocalDate(2026, 7, 31));
  for (final key in '22700'.split('')) {
    controller.pressKey(key);
  }
  return controller;
}

void main() {
  for (final theme in <(String, ThemeData)>[
    ('dark', AppTheme.dark()),
    ('light', AppTheme.light()),
  ]) {
    for (final scale in goldenScales) {
      testWidgets('retirement detail ${theme.$1} ${scale}x', (tester) async {
        await loadContourFonts();
        await tester.binding
            .setSurfaceSize(Size(420, scale == 1.0 ? 2000 : 2800));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          goldenApp(
            theme: theme.$2,
            section: Section.wealth,
            textScale: scale,
            child: X41cRetirement(
              gateway: _RetirementGateway(),
              accountId: 'p',
              onBack: () {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(
            'screens_x41c_retirement_${theme.$1}_${scale}x.png',
          ),
        );
      });

      testWidgets('deposit detail ${theme.$1} ${scale}x', (tester) async {
        await loadContourFonts();
        await tester.binding
            .setSurfaceSize(Size(420, scale == 1.0 ? 2000 : 2800));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          goldenApp(
            theme: theme.$2,
            section: Section.wealth,
            textScale: scale,
            child: X41fDeposit(
              gateway: _DepositDetailGateway(),
              accountId: 'd',
              onBack: () {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(
            'screens_x41f_deposit_${theme.$1}_${scale}x.png',
          ),
        );
      });

      testWidgets('car detail ${theme.$1} ${scale}x', (tester) async {
        await loadContourFonts();
        await tester.binding
            .setSurfaceSize(Size(420, scale == 1.0 ? 1800 : 2600));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          goldenApp(
            theme: theme.$2,
            section: Section.wealth,
            textScale: scale,
            child: X41eCar(
              gateway: _VehicleDetailGateway(),
              accountId: 'v',
              onBack: () {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('screens_x41e_car_${theme.$1}_${scale}x.png'),
        );
      });

      testWidgets('update value sheet ${theme.$1} ${scale}x', (tester) async {
        await loadContourFonts();
        await tester.binding
            .setSurfaceSize(Size(420, scale == 1.0 ? 900 : 1400));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          goldenApp(
            theme: theme.$2,
            section: Section.wealth,
            textScale: scale,
            child: Material(
              color: theme.$2.extension<ContourTokens>()!.surfacePage,
              child: Align(
                alignment: Alignment.bottomCenter,
                child: AppSheet(
                  title: 'Update value',
                  semanticLabel: 'Update value',
                  children: <Widget>[
                    X41bUpdateValueSheet(
                      initialValue: Money.fromMinor(
                        2393395,
                        Currency.of('USD'),
                      ),
                      initialDate: LocalDate(2026, 7, 31),
                      currencyCode: 'USD',
                      onSave: (_) {},
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(
            'screens_x41b_update_value_${theme.$1}_${scale}x.png',
          ),
        );
      });

      testWidgets('account detail ${theme.$1} ${scale}x', (tester) async {
        await loadContourFonts();
        await tester.binding
            .setSurfaceSize(Size(420, scale == 1.0 ? 1800 : 2600));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          goldenApp(
            theme: theme.$2,
            section: Section.wealth,
            textScale: scale,
            child: X41AccountDetail(
              gateway: _DetailGateway(_detailView()),
              accountId: 'a',
              today: LocalDate(2026, 10, 14),
              onBack: () {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('screens_x41_account_${theme.$1}_${scale}x.png'),
        );
      });

      testWidgets('add type chooser ${theme.$1} ${scale}x', (tester) async {
        await loadContourFonts();
        await tester.binding.setSurfaceSize(
          Size(420, scale == 1.0 ? 1500 : 2000),
        );
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          goldenApp(
            theme: theme.$2,
            section: Section.wealth,
            textScale: scale,
            child: X42AddChooser(
              gateway: _ChooserGateway(),
              onClose: () {},
              onPick: (_) {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(
            'screens_x42_add_type_${theme.$1}_${scale}x.png',
          ),
        );
      });
      testWidgets('account editor ${theme.$1} ${scale}x', (tester) async {
        await loadContourFonts();
        await tester.binding.setSurfaceSize(
          Size(420, scale == 1.0 ? 1800 : 2400),
        );
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final controller = _draft(
          kind: AccountKind.bank,
          name: 'Checking',
          amount: '6450',
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          goldenApp(
            theme: theme.$2,
            section: Section.wealth,
            textScale: scale,
            child: X42bAccountEditor(
              gateway: FakeAccountsGateway(),
              today: LocalDate(2026, 11, 22),
              controller: controller,
              onClose: () {},
              onSaved: (_) {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(
            'screens_x42b_account_editor_${theme.$1}_${scale}x.png',
          ),
        );
      });

      testWidgets('account card editor ${theme.$1} ${scale}x', (tester) async {
        await loadContourFonts();
        await tester.binding.setSurfaceSize(
          Size(420, scale == 1.0 ? 1800 : 2400),
        );
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final controller = _draft(
          kind: AccountKind.card,
          name: 'Visa',
          amount: '1240',
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          goldenApp(
            theme: theme.$2,
            section: Section.wealth,
            textScale: scale,
            child: X42bAccountEditor(
              gateway: FakeAccountsGateway(),
              today: LocalDate(2026, 11, 22),
              controller: controller,
              onClose: () {},
              onSaved: (_) {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(
            'screens_x42b_account_card_${theme.$1}_${scale}x.png',
          ),
        );
      });

      testWidgets('account broker editor ${theme.$1} ${scale}x',
          (tester) async {
        await loadContourFonts();
        await tester.binding.setSurfaceSize(
          Size(420, scale == 1.0 ? 1800 : 2400),
        );
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final controller = _draft(
          kind: AccountKind.brokerage,
          name: 'Brokerage',
          amount: '129800',
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          goldenApp(
            theme: theme.$2,
            section: Section.wealth,
            textScale: scale,
            child: X42bAccountEditor(
              gateway: FakeAccountsGateway(),
              today: LocalDate(2026, 11, 22),
              controller: controller,
              kind: AccountKind.brokerage,
              onClose: () {},
              onSaved: (_) {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(
            'screens_x42b_account_broker_${theme.$1}_${scale}x.png',
          ),
        );
      });

      testWidgets('deposit editor ${theme.$1} ${scale}x', (tester) async {
        await loadContourFonts();
        await tester.binding.setSurfaceSize(
          Size(420, scale == 1.0 ? 2200 : 3000),
        );
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final controller = _depositDraft();
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          goldenApp(
            theme: theme.$2,
            section: Section.wealth,
            textScale: scale,
            child: X42bDepositEditor(
              gateway: _DepositGateway(),
              today: LocalDate(2026, 10, 13),
              controller: controller,
              onClose: () {},
              onSaved: (_) {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(
            'screens_x42b_deposit_${theme.$1}_${scale}x.png',
          ),
        );
      });

      testWidgets('card editor ${theme.$1} ${scale}x', (tester) async {
        await loadContourFonts();
        await tester.binding.setSurfaceSize(
          Size(420, scale == 1.0 ? 2400 : 3200),
        );
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final controller = _cardDraft();
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          goldenApp(
            theme: theme.$2,
            section: Section.wealth,
            textScale: scale,
            child: X42bCardEditor(
              gateway: _CardGateway(),
              accounts: _ChooserGateway(),
              today: LocalDate(2026, 10, 13),
              controller: controller,
              onClose: () {},
              onSaved: (_) {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(
            'screens_x42b_card_${theme.$1}_${scale}x.png',
          ),
        );
      });

      testWidgets('loan editor ${theme.$1} ${scale}x', (tester) async {
        await loadContourFonts();
        await tester.binding.setSurfaceSize(
          Size(420, scale == 1.0 ? 2400 : 3400),
        );
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final controller = _loanDraft();
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          goldenApp(
            theme: theme.$2,
            section: Section.wealth,
            textScale: scale,
            child: X42bLoanEditor(
              gateway: _LoanGateway(),
              accounts: _ChooserGateway(),
              controller: controller,
              onClose: () {},
              onSaved: (_) {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(
            'screens_x42b_loan_${theme.$1}_${scale}x.png',
          ),
        );
      });

      testWidgets('pension editor ${theme.$1} ${scale}x', (tester) async {
        await loadContourFonts();
        await tester.binding.setSurfaceSize(
          Size(420, scale == 1.0 ? 2200 : 3000),
        );
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final controller = _pensionDraft();
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          goldenApp(
            theme: theme.$2,
            section: Section.wealth,
            textScale: scale,
            child: X42bPensionEditor(
              gateway: _PensionGateway(),
              today: LocalDate(2026, 10, 13),
              controller: controller,
              onClose: () {},
              onSaved: (_) {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(
            'screens_x42b_pension_${theme.$1}_${scale}x.png',
          ),
        );
      });

      testWidgets('vehicle editor ${theme.$1} ${scale}x', (tester) async {
        await loadContourFonts();
        await tester.binding.setSurfaceSize(
          Size(420, scale == 1.0 ? 1800 : 2600),
        );
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final controller = _vehicleDraft();
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          goldenApp(
            theme: theme.$2,
            section: Section.wealth,
            textScale: scale,
            child: X42bVehicleEditor(
              gateway: _VehicleGateway(),
              controller: controller,
              onClose: () {},
              onSaved: (_) {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(
            'screens_x42b_vehicle_${theme.$1}_${scale}x.png',
          ),
        );
      });

      testWidgets('gold and silver editor ${theme.$1} ${scale}x',
          (tester) async {
        await loadContourFonts();
        await tester.binding.setSurfaceSize(
          Size(420, scale == 1.0 ? 2100 : 3000),
        );
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final controller = _metalDraft();
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          goldenApp(
            theme: theme.$2,
            section: Section.wealth,
            textScale: scale,
            child: X42bPreciousMetalEditor(
              gateway: _PreciousMetalGateway(),
              today: LocalDate(2026, 10, 13),
              controller: controller,
              onClose: () {},
              onSaved: (_) {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(
            'screens_x42b_precious_metal_${theme.$1}_${scale}x.png',
          ),
        );
      });

      testWidgets('account date sheet ${theme.$1} ${scale}x', (tester) async {
        await loadContourFonts();
        await tester.binding.setSurfaceSize(const Size(420, 720));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          goldenApp(
            theme: theme.$2,
            section: Section.wealth,
            textScale: scale,
            child: Material(
              color: theme.$2.extension<ContourTokens>()!.surfacePage,
              child: Align(
                alignment: Alignment.bottomCenter,
                child: AppSheet(
                  title: 'Balance date',
                  semanticLabel: 'Choose the balance date',
                  children: <Widget>[
                    AccountDateSheet(initial: LocalDate(2026, 11, 22)),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(
            'screens_x42b_account_date_${theme.$1}_${scale}x.png',
          ),
        );
      });

      testWidgets('account picker ${theme.$1} ${scale}x', (tester) async {
        await loadContourFonts();
        await tester.binding.setSurfaceSize(const Size(420, 720));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          goldenApp(
            theme: theme.$2,
            section: Section.wealth,
            textScale: scale,
            child: Material(
              color: theme.$2.extension<ContourTokens>()!.surfacePage,
              child: const Align(
                alignment: Alignment.bottomCenter,
                child: AppSheet(
                  title: 'Choose an account',
                  semanticLabel: 'Choose an account',
                  children: <Widget>[
                    AccountPickerSheet(
                      accounts: <AccountSummary>[
                        AccountSummary(
                          id: 'a',
                          name: 'Checking',
                          kind: AccountKind.bank,
                          currencyCode: 'USD',
                          balanceMinor: 645000,
                        ),
                        AccountSummary(
                          id: 'b',
                          name: 'Visa',
                          kind: AccountKind.card,
                          currencyCode: 'USD',
                          balanceMinor: -124000,
                        ),
                        AccountSummary(
                          id: 'c',
                          name: 'Savings',
                          kind: AccountKind.bank,
                          currencyCode: 'USD',
                          balanceMinor: null,
                        ),
                      ],
                      onSelected: _noop,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(
            'screens_x42b_account_picker_${theme.$1}_${scale}x.png',
          ),
        );
      });
    }
  }
}

void _noop(AccountSummary account) {}
