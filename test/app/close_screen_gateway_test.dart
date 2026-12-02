// SPEC 6.9; DECISIONS `CLOSED-G10`, `CLOSE-PROGRESS`: the close screens' port.
//
// A saved close is read back as closed, and the Home row then hides. The save
// writes the progress row, one revision and its pins in one command.

import 'package:contour/app/close_gateway.dart';
import 'package:contour/app/close_screen_gateway.dart';
import 'package:contour/app/close_summary_gateway.dart';
import 'package:contour/core/dates.dart';
import 'package:contour/core/money.dart';
import 'package:contour/core/percent.dart';
import 'package:contour/data/db/db.dart';
import 'package:contour/data/repositories/accounts.dart';
import 'package:contour/data/repositories/inbox.dart';
import 'package:contour/data/repositories/month_close.dart';
import 'package:contour/domain/month_close/month_close.dart';
import 'package:contour/features/plan/close_summary.dart';
import 'package:contour/features/wealth/wealth_models.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

const String _account = '00000000-0000-7000-8000-0000000000a1';

String _id(int n) =>
    '00000000-0000-7000-8000-${n.toRadixString(16).padLeft(12, '0')}';

final class _Summary implements CloseSummaryGateway {
  @override
  Future<MonthSummary?> load() async => MonthSummary(
        month: LocalDate(2026, 9, 1),
        currency: Currency.usd,
        moneyIn: Money.fromMinor(820000, Currency.usd),
        spent: Money.fromMinor(432000, Currency.usd),
        kept: Money.fromMinor(388000, Currency.usd),
        keptPercent: Percent.fromPoints(Decimal.parse('47.3')),
        previousKeptPercent: Percent.fromPoints(Decimal.fromInt(41)),
        trend: const <KeptMonth>[],
        netWorth: Money.fromMinor(18233200, Currency.usd),
        netWorthChange: null,
        limit: Money.fromMinor(520000, Currency.usd),
        largestCategory: null,
        feesAndInterest: null,
      );
}

final class _Wealth implements WealthGateway {
  @override
  Future<WealthView> load(WealthPeriod period, {LocalDate? asOf}) async =>
      WealthView(
        currencyCode: 'USD',
        today: asOf ?? LocalDate(2026, 10, 2),
        period: period,
        netWorthMinor: 18233200,
        changeMinor: null,
        changeShare: null,
        points: const <WealthPoint>[],
        ownMinor: 18748700,
        oweMinor: 515500,
        ownTypes: const <WealthType>[],
        oweTypes: const <WealthType>[],
        accountCount: 4,
        inboxCount: 0,
      );
}

void main() {
  late Vault vault;
  late CommandRepository commands;
  late MonthCloseRepository monthCloses;
  late SqlCloseScreenGateway gateway;
  var nextId = 800;

  setUp(() async {
    vault = await Vault.openInMemory(
      cipher: const UnverifiedOpenCipher(),
      keySource: () => 'ff' * 32,
      dbEpochFactory: () => '00000000-0000-7000-8000-000000000001',
    );
    DateTime clock() => DateTime.utc(2026, 10, 2, 9);
    commands = CommandRepository(
      db: vault.database,
      clockUtc: clock,
      newOperationId: () => _id(nextId++),
    );
    monthCloses = MonthCloseRepository(db: vault.database, clockUtc: clock);
    gateway = SqlCloseScreenGateway(
      coverage: SqlCloseCoverageGateway(
        accounts: AccountRepository(db: vault.database, clockUtc: clock),
        inbox: InboxRepository(
          db: vault.database,
          commands: commands,
          clockUtc: clock,
        ),
        monthCloses: monthCloses,
        today: () => LocalDate(2026, 10, 2),
        closeMonth: (LocalDate today) => LocalDate(2026, 9, 1),
      ),
      monthCloses: monthCloses,
      monthSummary: _Summary(),
      wealth: _Wealth(),
      commands: commands,
      today: () => LocalDate(2026, 10, 2),
      closeMonth: (LocalDate today) => LocalDate(2026, 9, 1),
      newId: () => _id(nextId++),
      newOperationId: () => _id(nextId++),
    );
    await vault.database.customStatement(
      "INSERT INTO currencies (code, minor_digits) VALUES ('USD', 2)",
    );
    await vault.database.customStatement(
      'INSERT INTO accounts (id, created_at, updated_at, deleted_at, '
      'revision, name, type, currency, institution, is_liability, is_liquid, '
      'include_in_net_worth, archived) '
      "VALUES (?, 0, 0, NULL, 1, 'Checking', 'bank', 'USD', NULL, 0, 1, 1, 0)",
      [_account],
    );
  });

  tearDown(() async {
    await commands.dispose();
    await vault.close();
  });

  test('before a save the month is open', () async {
    final view = await gateway.load();
    expect(view, isNotNull);
    expect(view!.saved, isFalse);
    expect(view.plan.month, LocalDate(2026, 9, 1));
  });

  test('a saved close reads back as closed and hides the Home row', () async {
    await gateway.save();

    final view = await gateway.load();
    expect(view!.saved, isTrue);
    expect(await monthCloses.isClosed('2026-09'), isTrue);

    final saved = await monthCloses.latest('2026-09');
    expect(saved!.sequence, 1);
    expect(saved.totalAssetsMinor, 18748700);
    expect(saved.totalLiabilitiesMinor, 515500);
    expect(saved.valueState, 'known');
    expect(await monthCloses.pinsFor(_id(nextId - 3)), isEmpty);
  });

  test('a skip records progress and keeps the month open', () async {
    // The account has no anchor, so its statement step is open and skippable.
    await gateway.skip(CloseStepKind.statements);

    final view = await gateway.load();
    expect(view!.saved, isFalse);
    expect(view.plan.steps.first.skipped, isTrue);
    // The remaining open steps keep the save step closed.
    expect(view.plan.canSave, isFalse);
    expect(await monthCloses.isClosed('2026-09'), isFalse);
  });
}
