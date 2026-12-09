// P29 app composition (PF-01: synthetic or simulator-only data; never a
// release path).
//
// One debug-only wiring for every gateway. The demo bootstrap seeds synthetic
// rows; `main_real.dart` opens an empty persistent vault for simulator use.
// Both run behind kDebugMode and use `UnverifiedOpenCipher` until DB-A and
// PF-01 close. The release path stays in `main.dart` and still waits for
// DB-A, PF-01 and the tab shell.
//
// DECISION-PENDING: PF-01, T07-CIPHER-BUILD.
library;

import 'dart:convert';

import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../data/db/db.dart';
import '../../data/projections/category_read.dart';
import '../../data/projections/money_in.dart';
import '../../data/projections/spending.dart';
import '../../data/repositories/accounts.dart';
import '../../data/repositories/budgets.dart';
import '../../data/repositories/categories.dart';
import '../../data/repositories/drafts.dart';
import '../../data/repositories/equity.dart';
import '../../data/repositories/history.dart';
import '../../data/repositories/imports.dart';
import '../../data/repositories/inbox.dart';
import '../../data/repositories/investments.dart';
import '../../data/repositories/month_close.dart';
import '../../data/repositories/occurrences.dart';
import '../../data/repositories/payments.dart';
import '../../data/repositories/payments_read.dart';
import '../../data/repositories/portfolio.dart';
import '../../data/repositories/prices.dart';
import '../../data/repositories/schedules.dart';
import '../../data/repositories/transfers.dart';
import '../../data/repositories/write_plan.dart';
import '../../domain/periods/budget_month.dart';
import '../../domain/periods/period_math.dart';
import '../../domain/periods/period_range.dart';
import '../../features/home/home_main_number.dart';
import '../../features/import/import_models.dart';
import '../../features/wealth/wealth_models.dart';
import '../account_detail_gateway.dart';
import '../account_draft_store.dart';
import '../accounts_gateway.dart';
import '../cash_flow_gateway.dart';
import '../close_gateway.dart';
import '../close_screen_gateway.dart';
import '../close_summary_gateway.dart';
import '../demo/demo_gallery.dart';
import '../demo/equity_sample.dart';
import '../demo/investment_sample.dart';
import '../demo/sample_statement.dart';
import '../equity_gateway.dart';
import '../history_gateway.dart';
import '../home_gateway.dart';
import '../import_gateway.dart';
import '../import_intake.dart';
import '../inbox_gateway.dart';
import '../investment_event_gateway.dart';
import '../net_worth_bridge_gateway.dart';
import '../net_worth_flow_gateway.dart';
import '../net_worth_snapshot.dart';
import '../owe_gateway.dart';
import '../payment_draft_store.dart';
import '../payments_gateway.dart';
import '../payments_read_gateway.dart';
import '../plan_gateway.dart';
import '../portfolio_gateway.dart';
import '../portfolio_history_source.dart';
import '../recovery_gateway.dart';
import '../repeating_gateway.dart';
import '../returns_screen_gateway.dart';
import '../router.dart';
import '../search_gateway.dart';
import '../spending_gateway.dart';
import '../transfer_draft_store.dart';
import '../transfers_gateway.dart';
import '../wealth_gateway.dart';

/// Builds the debug app router over one vault.
///
/// [seed] writes the synthetic demo rows (the demo entry point). The real
/// simulator entry passes false, so a fresh install starts empty. [newId]
/// supplies the authored UUID source: the demo uses stable synthetic ids, the
/// real entry passes UUID v7. [syntheticSamples] controls the demo-only
/// targets and "Not in net worth" values; the real entry passes false.
final class AppComposition {
  const AppComposition._();

  static Future<ContourRouter> build({
    String? dbPath,
    Vault? vault,
    String mainCurrency = 'USD',
    Future<void> Function(String code)? onStartFromWelcome,
    VaultCipher cipher = const UnverifiedOpenCipher(),
    String Function() keySource = _syntheticKey,
    String Function()? newId,
    void Function(Vault vault)? onVault,
    bool seed = true,
    bool syntheticSamples = true,
    Widget? gallery = const DemoGallery(),
    String? initialLocation,
    ValueNotifier<HomeMainNumber>? homeMainNumber,
    Future<void> Function(HomeMainNumber value)? onHomeMainNumberChanged,
    RecoveryGateway Function(Vault vault)? recovery,
    Future<void> Function()? onRestored,
  }) async {
    assert(kDebugMode, 'The app composition is a debug-only path');
    final today = _localToday();
    final _IdSource? idSource = newId == null ? _IdSource() : null;
    final String Function() nextId = newId ?? idSource!.next;

    final Vault opened;
    if (vault != null) {
      opened = vault;
    } else if (dbPath == null || dbPath.isEmpty) {
      opened = await Vault.openInMemory(
        cipher: cipher,
        keySource: keySource,
        dbEpochFactory: nextId,
      );
    } else {
      // A real SQLite file, debug only. The cipher is the synthetic adapter
      // until DB-A and PF-01 close (DECISIONS P4-LOCAL-DEMO-VAULT and
      // DEV-REAL-SIMULATOR-APP).
      opened = await Vault.open(
        path: dbPath,
        cipher: cipher,
        keySource: keySource,
        dbEpochFactory: nextId,
      );
    }
    final db = opened.database;
    final recoveryGateway =
        recovery?.call(opened) ?? const UnavailableRecoveryGateway();
    onVault?.call(opened);
    final rows =
        await db.customSelect('SELECT COUNT(*) AS n FROM accounts').getSingle();
    final noAccounts = (rows.data['n'] as int) == 0;
    final needsSeed = seed && noAccounts;
    if (!needsSeed) {
      // The app reads one main currency (SPEC 4.4). A real first run has no
      // seed, so the currency row lands here before any read. Insert only
      // when absent: the identity guard rejects a duplicate insert.
      final minor = Currency.of(mainCurrency).minorUnits;
      await db.customStatement(
        'INSERT INTO currencies (code, minor_digits) '
        "SELECT '$mainCurrency', $minor "
        "WHERE NOT EXISTS (SELECT 1 FROM currencies WHERE code = '$mainCurrency')",
      );
    }

    DateTime clockUtc() => DateTime.now().toUtc();
    final commands = CommandRepository(
      db: db,
      clockUtc: clockUtc,
      newOperationId: nextId,
    );
    final accounts = AccountRepository(db: db, clockUtc: clockUtc);
    final investments = InvestmentRepository(db: db, clockUtc: clockUtc);
    final equity = EquityRepository(db: db, clockUtc: clockUtc);
    final prices = PriceRepository(db: db, clockUtc: clockUtc);
    final categories = CategoryRepository(db: db, clockUtc: clockUtc);
    final payments = PaymentRepository(db: db, clockUtc: clockUtc);
    final transfers = TransferRepository(db: db, clockUtc: clockUtc);
    final drafts = DraftRepository(db: db, clockUtc: clockUtc);
    final budgets = BudgetRepository(
      db: db,
      clockUtc: clockUtc,
      newId: nextId,
    );
    final schedules = ScheduleRepository(
      db: db,
      clockUtc: clockUtc,
      newId: nextId,
    );
    final occurrences = OccurrenceRepository(
      db: db,
      clockUtc: clockUtc,
      newId: nextId,
    );
    final spendingProjection = SpendingProjection(db: db, clockUtc: clockUtc);
    final moneyIn = MoneyInProjection(db: db);
    final inboxRepository = InboxRepository(
      db: db,
      commands: commands,
      clockUtc: clockUtc,
      newEntityId: nextId,
    );
    final historyRepository = HistoryRepository(db: db);
    final importStaging = ImportStagingRepository(
      db: db,
      clockUtc: clockUtc,
      newEntityId: nextId,
    );

    Future<void> run(
      WritePlan plan,
      String commandType,
      String formType,
      String resultJson,
    ) async {
      final operationId = nextId();
      await commands.prepare(
        operationId: operationId,
        commandType: commandType,
        draftId: nextId(),
        formType: formType,
        payloadJson: '{"v":1}',
        payloadVersion: 1,
        codecVersion: 1,
        schemaVersion: 1,
      );
      await commands.execute(
        operationId: operationId,
        changes: plan.changes,
        effects: plan.apply,
        resultJson: resultJson,
      );
    }

    // Accounts.
    if (needsSeed) {
      await db.customStatement(
        "INSERT INTO currencies (code, minor_digits) VALUES ('USD', 2)",
      );

      Future<String> createAccount(
        String name,
        String type,
        String currency,
        int openingMinor, {
        bool liability = false,
        bool liquid = false,
      }) async {
        final id = nextId();
        final anchorId = nextId();
        final create = accounts.planCreateAccount(
          id: id,
          name: name,
          type: type,
          currency: currency,
          isLiability: liability,
          isLiquid: liquid,
        );
        final opening = accounts.planSetOpeningBalance(
          accountId: id,
          anchorId: anchorId,
          date:
              addMonths(LocalDate(today.year, today.month, 1), -13).toString(),
          balanceMinor: liability ? -openingMinor : openingMinor,
          currency: currency,
        );
        await run(
          WritePlan(
            changes: <ChangeLogEntry>[...create.changes, ...opening.changes],
            apply: () async {
              await create.apply();
              await opening.apply();
            },
          ),
          'account.create',
          'account',
          '{"account":"$id"}',
        );
        return id;
      }

      final checking = await createAccount(
        'Checking',
        'bank',
        'USD',
        645000,
        liquid: true,
      );
      final savings = await createAccount(
        'Savings',
        'bank',
        'USD',
        1500000,
        liquid: true,
      );
      final card = await createAccount(
        'Visa card',
        'card',
        'USD',
        124000,
        liability: true,
      );
      final brokerage = await createAccount(
        'Brokerage',
        'brokerage',
        'USD',
        12980000,
      );
      // Keep the brokerage id used by the closing balance read.
      assert(brokerage.isNotEmpty);
      final car = await createAccount('Car', 'vehicle', 'USD', 1200000);
      final loan = await createAccount(
        'Car loan',
        'loan',
        'USD',
        840000,
        liability: true,
      );
      final deposit = await createAccount(
        'Harbor term deposit',
        'deposit',
        'USD',
        1000000,
      );
      final pension = await createAccount(
        'Workplace pension',
        'pension',
        'USD',
        2270000,
      );

      // Appendix A portfolio (P4-13): holdings, trades, quotes and FX.
      await InvestmentSample.seed(
        db: db,
        investments: investments,
        prices: prices,
        brokerageId: brokerage,
        newId: nextId,
        nowMs: clockUtc().millisecondsSinceEpoch,
        today: today,
        run: run,
      );

      // Shares from work (P4-09): one RSU grant on the brokerage account.
      await EquitySample.seed(
        investments: investments,
        prices: prices,
        equity: equity,
        brokerageId: brokerage,
        newId: nextId,
        today: today,
        run: run,
      );
      // A passed vest date without a confirmation becomes one toConfirm item
      // (F13 step 1). A second run creates no second row (F13-B).
      for (final grant in await equity.grants()) {
        for (final schedule in await equity.schedulesFor(grant.id)) {
          final plans = equity.planPassedEvents(
            grant: grant,
            schedule: schedule,
            events: await equity.eventsFor(grant.id),
            today: today,
            newId: nextId,
          );
          for (final plan in plans) {
            await run(plan, 'equity.generate', 'vestEvent', '{"v":1}');
          }
        }
      }

      // Value rules and debt details (SPEC 9.2; P4-VALUE-METHOD-BASIS).
      LocalDate thisYear(int month, int dayOfMonth) =>
          LocalDate(today.year, month, dayOfMonth);
      Future<void> saveRule(
        String accountId,
        String method,
        Map<String, Object?> parameters,
      ) async {
        await run(
          accounts.planSaveRule(
            id: nextId(),
            accountId: accountId,
            method: method,
            parametersJson:
                jsonEncode(<String, Object?>{'v': 1, ...parameters}),
          ),
          'account.saveRule',
          'rule',
          '{"v":1}',
        );
      }

      await saveRule(car, 'depreciation', <String, Object?>{
        'annualRate': '0.10',
      });
      await saveRule(deposit, 'interest', <String, Object?>{
        'annualRate': '0.041',
        'compounding': 'monthly',
        'start': thisYear(2, 12).toString(),
        'maturity': thisYear(11, 12).toString(),
        'renewsAutomatically': false,
      });
      await saveRule(pension, 'contribution', <String, Object?>{
        'monthlyContributionMinor': 50000,
        'employerContributionMinor': 0,
        'annualRate': '0.05',
        'contributionDay': 31,
      });
      await run(
        accounts.planSaveLoanDetails(
          id: nextId(),
          accountId: loan,
          originalMinor: 2000000,
          rate: Decimal.parse('0.07'),
          rateType: 'fixed',
          emiMinor: 42000,
          emiDay: 30,
          endDate: '2028-08-30',
          payingAccountId: checking,
        ),
        'account.saveLoanDetails',
        'loan',
        '{"v":1}',
      );
      await run(
        accounts.planSaveCardDetails(
          id: nextId(),
          accountId: card,
          creditLimitMinor: 600000,
          statementDay: 12,
          dueDay: 22,
          minimumRuleJson: '{"v":1,"source":"statement"}',
          payingAccountId: checking,
          annualFeeMinor: 9500,
          annualFeeDate: LocalDate(today.year + 1, 2, 2).toString(),
        ),
        'account.saveCardDetails',
        'card',
        '{"v":1}',
      );
      // The newest card statement: the current month's close and due date.
      await db.customStatement(
        'INSERT INTO card_statements (id, created_at, updated_at, deleted_at, '
        'revision, account_id, close_date, due_date, full_amount_minor, '
        'minimum_minor, currency, source_identity_id, supersedes_statement_id) '
        "VALUES (?, ?, ?, NULL, 1, ?, ?, ?, 124000, 4000, 'USD', NULL, NULL)",
        [
          nextId(),
          clockUtc().millisecondsSinceEpoch,
          clockUtc().millisecondsSinceEpoch,
          card,
          thisYear(today.month, 12).toString(),
          thisYear(today.month, 22).toString(),
        ],
      );

      // Categories.
      const expenseNames = <String>[
        'Rent',
        'Groceries',
        'Dining',
        'Coffee',
        'Transport',
        'Shopping',
        'Utilities',
        'Subscriptions',
      ];
      final expenseIds = <String, String>{};
      const essentials = <String>{
        'Rent',
        'Groceries',
        'Transport',
        'Utilities',
      };
      for (var index = 0; index < expenseNames.length; index++) {
        final id = nextId();
        expenseIds[expenseNames[index]] = id;
        await run(
          categories.planCreateCategory(
            id: id,
            name: expenseNames[index],
            kind: 'expense',
            sortOrder: index,
            isEssential: essentials.contains(expenseNames[index]),
          ),
          'category.create',
          'category',
          '{"category":"$id"}',
        );
      }
      final salaryId = nextId();
      await run(
        categories.planCreateCategory(
          id: salaryId,
          name: 'Salary',
          kind: 'income',
          sortOrder: 0,
        ),
        'category.create',
        'category',
        '{"category":"$salaryId"}',
      );

      // Budget limits for this month.
      final month = BudgetMonth.containing(today);
      final monthKey = '${month.start.year.toString().padLeft(4, '0')}-'
          '${month.start.month.toString().padLeft(2, '0')}';
      await run(
        await budgets.planSaveLimits(
          month: monthKey,
          currency: 'USD',
          startDate: month.start.toString(),
          endDate: month.end.toString(),
          limits: <String, int>{
            expenseIds['Rent']!: 180000,
            expenseIds['Groceries']!: 120000,
            expenseIds['Dining']!: 60000,
            expenseIds['Shopping']!: 50000,
            expenseIds['Transport']!: 40000,
            expenseIds['Utilities']!: 30000,
            expenseIds['Subscriptions']!: 10000,
          },
        ),
        'budget.saveLimits',
        'budget',
        '{"month":"$monthKey"}',
      );

      // Payments of this month.
      LocalDate day(int value) => LocalDate(
            today.year,
            today.month,
            value > today.day ? today.day : value,
          );
      Future<void> payment({
        required String accountId,
        required String date,
        required int amountMinor,
        required String kind,
        String? merchant,
        String? categoryId,
      }) async {
        final id = nextId();
        await run(
          payments.planCreate(
            NewPayment(
              id: id,
              eventId: nextId(),
              accountId: accountId,
              date: date,
              amountMinor: amountMinor,
              currency: 'USD',
              kind: kind,
              merchantName: merchant,
              categoryId: categoryId,
            ),
          ),
          'payment.create',
          'payment',
          '{"payment":"$id"}',
        );
      }

      // Twelve earlier months, so the net worth line has real points.
      for (var back = 12; back >= 1; back--) {
        final base = addMonths(month.start, -back);
        await payment(
          accountId: checking,
          date: LocalDate(base.year, base.month, 1).toString(),
          amountMinor: 400000,
          kind: 'income',
          merchant: 'Acme salary',
          categoryId: salaryId,
        );
        await payment(
          accountId: checking,
          date: LocalDate(base.year, base.month, 2).toString(),
          amountMinor: -120000,
          kind: 'expense',
          merchant: 'Rent',
          categoryId: expenseIds['Rent'],
        );
        await payment(
          accountId: checking,
          date: LocalDate(base.year, base.month, 6).toString(),
          amountMinor: -45000,
          kind: 'expense',
          merchant: 'Whole Foods',
          categoryId: expenseIds['Groceries'],
        );
      }

      await payment(
        accountId: checking,
        date: day(1).toString(),
        amountMinor: 820000,
        kind: 'income',
        merchant: 'Acme salary',
        categoryId: salaryId,
      );
      await payment(
        accountId: checking,
        date: day(1).toString(),
        amountMinor: -180000,
        kind: 'expense',
        merchant: 'Rent',
        categoryId: expenseIds['Rent'],
      );
      await payment(
        accountId: card,
        date: day(5).toString(),
        amountMinor: -8412,
        kind: 'expense',
        merchant: 'Whole Foods',
        categoryId: expenseIds['Groceries'],
      );
      await payment(
        accountId: card,
        date: day(9).toString(),
        amountMinor: -5200,
        kind: 'expense',
        merchant: 'Cafe Nero',
        categoryId: expenseIds['Dining'],
      );
      await payment(
        accountId: checking,
        date: day(8).toString(),
        amountMinor: -12000,
        kind: 'expense',
        merchant: 'City power',
        categoryId: expenseIds['Utilities'],
      );
      await payment(
        accountId: card,
        date: day(15).toString(),
        amountMinor: -24000,
        kind: 'expense',
        merchant: 'Uniqlo',
        categoryId: expenseIds['Shopping'],
      );
      await payment(
        accountId: checking,
        date: day(18).toString(),
        amountMinor: -3000,
        kind: 'expense',
        merchant: 'Metro',
        categoryId: expenseIds['Transport'],
      );
      await payment(
        accountId: card,
        date: day(18).toString(),
        amountMinor: -1799,
        kind: 'expense',
        merchant: 'Netflix',
        categoryId: expenseIds['Subscriptions'],
      );
      await payment(
        accountId: checking,
        date: day(20).toString(),
        amountMinor: -3175,
        kind: 'expense',
        merchant: 'PX Market',
        categoryId: expenseIds['Groceries'],
      );
      await payment(
        accountId: card,
        date: day(21).toString(),
        amountMinor: -640,
        kind: 'expense',
        merchant: 'Starbucks',
        categoryId: expenseIds['Coffee'],
      );

      // One transfer between two owned accounts.
      final transferEvent = nextId();
      await run(
        transfers.planCreate(
          NewTransfer(
            eventId: transferEvent,
            linkId: nextId(),
            sendingId: nextId(),
            receivingId: nextId(),
            fromAccountId: checking,
            toAccountId: savings,
            date: day(10).toString(),
            amountMinor: 50000,
            currency: 'USD',
          ),
        ),
        'transfer.create',
        'transfer',
        '{"event":"$transferEvent"}',
      );

      // Repeating payments.
      Future<void> schedule(
        String name,
        int amountMinor,
        String rrule,
        String startDate, {
        String kind = 'subscription',
        String? accountId,
      }) async {
        final id = nextId();
        await run(
          schedules.planCreate(
            scheduleId: id,
            fields: ScheduleFields(
              name: name,
              kind: kind,
              currency: 'USD',
              accountId: accountId ?? card,
              amountMinor: amountMinor,
              startDate: startDate,
              rrule: rrule,
            ),
          ),
          'schedule.create',
          'schedule',
          '{"schedule":"$id"}',
        );
      }

      await schedule(
        'VTI',
        50000,
        'FREQ=MONTHLY;BYMONTHDAY=25',
        day(25).toString(),
        kind: 'investment',
        accountId: checking,
      );
      await schedule(
        'Netflix',
        1799,
        'FREQ=MONTHLY;BYMONTHDAY=18',
        day(18).toString(),
      );
      await schedule(
        'Rent',
        180000,
        'FREQ=MONTHLY;BYMONTHDAY=1',
        day(1).toString(),
        kind: 'bill',
      );
      await schedule(
        'Car insurance',
        78000,
        'FREQ=YEARLY;BYMONTH=${(today.month + 3 - 1) % 12 + 1};'
            'BYMONTHDAY=4',
        LocalDate(
          today.month > 9 ? today.year + 1 : today.year,
          (today.month + 3 - 1) % 12 + 1,
          4,
        ).toString(),
        kind: 'premium',
      );

      // Expected occurrences for this month.
      final generator = OccurrenceGenerator(
        db: db,
        clockUtc: clockUtc,
        newId: nextId,
      );
      await generator.generate(
        window: DateRange(month.start, addDays(today, 30)),
      );

      // Rules.
      Future<void> rule(String pattern, String categoryId) async {
        final id = nextId();
        await run(
          categories.planCreateRule(
            id: id,
            matchType: 'merchantContains',
            pattern: pattern,
            categoryId: categoryId,
            createdFrom: 'user',
          ),
          'categoryRule.create',
          'categoryRule',
          '{"rule":"$id"}',
        );
      }

      await rule('Whole Foods', expenseIds['Groceries']!);
      await rule('Uber', expenseIds['Transport']!);
    } // needsSeed

    // Gateways.
    final accountsGateway = SqlAccountsGateway(
      accounts: accounts,
      commands: commands,
      today: () => today,
      newId: nextId,
    );
    final paymentsGateway = SqlPaymentsGateway(
      accounts: accounts,
      categories: categories,
      payments: payments,
      commands: commands,
      today: () => today,
      newId: nextId,
      lastCurrency: () => mainCurrency,
    );
    final transfersGateway = SqlTransfersGateway(
      accounts: accounts,
      transfers: transfers,
      commands: commands,
      today: () => today,
      newId: nextId,
    );
    final paymentReads = PaymentReadRepository(db: db);
    final accountDetailGateway = SqlAccountDetailGateway(
      accounts: accounts,
      commands: commands,
      payments: paymentReads,
      today: () => today,
      newId: nextId,
    );
    final paymentsReadGateway = SqlPaymentsReadGateway(
      payments: payments,
      paymentReads: paymentReads,
      categoryReads: CategoryReadRepository(db: db),
      budgets: budgets,
      accounts: accounts,
      categories: categories,
      commands: commands,
      today: () => today,
      newOperationId: nextId,
      currencyCode: mainCurrency,
    );
    final repeatingGateway = SqlRepeatingGateway(
      schedules: schedules,
      occurrences: occurrences,
      categories: categories,
      accounts: accounts,
      commands: commands,
      today: () => today,
      newOperationId: nextId,
      currencyCode: mainCurrency,
    );
    final spendingGateway = SqlSpendingGateway(
      spending: spendingProjection,
      moneyIn: moneyIn,
      budgets: budgets,
      categories: categories,
      commands: commands,
      today: () => today,
      newOperationId: nextId,
      repeating: repeatingGateway,
      paymentsRead: paymentsReadGateway,
      currencyCode: mainCurrency,
    );
    final inboxGateway = SqlInboxGateway(
      inbox: inboxRepository,
      today: () => today,
      newId: nextId,
    );
    final importGateway = SqlImportGateway(imports: importStaging);
    final demoTargetMinor = syntheticSamples ? 100000000 : null;
    final demoTargetDate = syntheticSamples ? LocalDate(2040, 12, 1) : null;
    final portfolioGateway = SqlPortfolioGateway(
      portfolio: PortfolioRepository(db: db, clockUtc: clockUtc),
      accounts: accounts,
      schedules: schedules,
      today: () => today,
      heroSeries: syntheticSamples ? InvestmentSample.heroSeries() : const [],
    );
    final netWorthBridgeGateway = SqlNetWorthBridgeGateway(
      snapshots: SqlNetWorthSnapshotGateway(
        accounts: accounts,
        portfolio: PortfolioRepository(db: db, clockUtc: clockUtc),
        prices: prices,
        mainCurrency: Currency.of(mainCurrency),
      ),
      flows: SqlNetWorthFlowGateway(
        db: db,
        mainCurrency: Currency.of(mainCurrency),
      ),
      today: () => today,
    );
    final wealthGateway = SqlWealthGateway(
      accounts: accounts,
      inbox: inboxRepository,
      today: () => today,
      currencyCode: mainCurrency,
      // The same synthetic demo target as Home (SPEC 13.2 sample).
      targetMinor: demoTargetMinor,
      targetDate: demoTargetDate,
      // Synthetic "Not in net worth" values from the SCREENS X40 sample.
      // The real entry passes none until the records exist.
      unvestedMinor: syntheticSamples ? 3159500 : null,
      owedToYouMinor: syntheticSamples ? 264000 : null,
      dividendsMinor: syntheticSamples ? 24500 : null,
    );
    // The month close (CLOSED-G10): coverage, progress, summary and the
    // screens' port. The close month is the last completed month.
    LocalDate closeMonthOf(LocalDate today) => today.month == 1
        ? LocalDate(today.year - 1, 12, 1)
        : LocalDate(today.year, today.month - 1, 1);
    final monthCloses = MonthCloseRepository(db: db, clockUtc: clockUtc);
    final closeScreenGateway = SqlCloseScreenGateway(
      coverage: SqlCloseCoverageGateway(
        accounts: accounts,
        inbox: inboxRepository,
        monthCloses: monthCloses,
        today: () => today,
        closeMonth: closeMonthOf,
      ),
      monthCloses: monthCloses,
      monthSummary: SqlCloseSummaryGateway(
        spending: spendingGateway,
        wealth: wealthGateway,
        today: () => today,
        closeMonth: closeMonthOf,
        currencyCode: mainCurrency,
      ),
      wealth: wealthGateway,
      commands: commands,
      today: () => today,
      closeMonth: closeMonthOf,
      newId: nextId,
      newOperationId: nextId,
      currencyCode: mainCurrency,
      onSaved: () async {
        await recoveryGateway.makeSnapshot();
      },
    );
    final homeGateway = SqlHomeGateway(
      accounts: accounts,
      categories: categories,
      inbox: inboxRepository,
      schedules: schedules,
      occurrences: occurrences,
      spending: spendingGateway,
      portfolio: portfolioGateway,
      today: () => today,
      currencyCode: mainCurrency,
      // Synthetic demo target (SPEC 13.2 sample). The real entry and the
      // release path pass none until the goals record ships (G09, v1.1).
      netWorthTargetMinor: demoTargetMinor,
      netWorthTargetDate: demoTargetDate,
      close: closeScreenGateway,
    );
    final planGateway = SqlPlanGateway(
      occurrences: occurrences,
      today: () => today,
    );
    final holdingDetailGateway = SqlHoldingDetailGateway(
      portfolio: PortfolioRepository(db: db, clockUtc: clockUtc),
      prices: prices,
      accounts: accounts,
      today: () => today,
      portfolioValue: () async => (await portfolioGateway.load())?.value,
      netWorth: () async {
        final view = await wealthGateway.load(WealthPeriod.max);
        final minor = view.netWorthMinor;
        return minor == null
            ? null
            : Money.fromMinor(minor, Currency.of(mainCurrency));
      },
    );
    final gainsGateway = SqlGainsGateway(
      portfolio: PortfolioRepository(db: db, clockUtc: clockUtc),
      today: () => today,
      portfolioValue: () async => (await portfolioGateway.load())?.value,
    );
    final dividendsGateway = SqlDividendsGateway(
      portfolio: PortfolioRepository(db: db, clockUtc: clockUtc),
      today: () => today,
    );
    final insightsGateway = SqlInsightsGateway(
      portfolio: PortfolioRepository(db: db, clockUtc: clockUtc),
      portfolioView: portfolioGateway,
      today: () => today,
    );
    final cashFlowGateway = SqlCashFlowGateway(
      accounts: accounts,
      occurrences: occurrences,
      today: () => today,
    );
    final equityGateway = SqlEquityGateway(
      equity: equity,
      investments: investments,
      prices: prices,
      today: () => today,
      // The X49 share of net worth reads the same total as X40.
      netWorthMinor: () async =>
          (await wealthGateway.load(WealthPeriod.max)).netWorthMinor,
    );
    final oweGateway = SqlOweGateway(
      accounts: accounts,
      payments: paymentReads,
      today: () => today,
      cashFlow: cashFlowGateway,
      spending: spendingGateway,
      currencyCode: mainCurrency,
    );
    final historyGateway = SqlHistoryGateway(
      history: historyRepository,
      payments: payments,
      transfers: transfers,
      inbox: inboxRepository,
      commands: commands,
      newId: nextId,
    );

    final historySource = PortfolioHistorySource(
      portfolio: PortfolioRepository(db: db, clockUtc: clockUtc),
      accounts: accounts,
      mainCurrency: Currency.of(mainCurrency),
    );
    final returnsGateway = SqlReturnsScreenGateway(
      history: historySource,
      today: () => today,
      currency: Currency.of(mainCurrency),
    );

    final eventGateway = SqlInvestmentEventGateway(
      accounts: accounts,
      investments: investments,
      commands: commands,
      today: () => today,
      newId: nextId,
      newOperationId: nextId,
    );

    return ContourRouter(
      accounts: accountsGateway,
      deposits: accountsGateway,
      pensions: accountsGateway,
      cards: accountsGateway,
      loans: accountsGateway,
      vehicles: accountsGateway,
      preciousMetals: accountsGateway,
      accountDetails: accountDetailGateway,
      cashFlow: cashFlowGateway,
      owe: oweGateway,
      portfolio: portfolioGateway,
      holdingDetail: holdingDetailGateway,
      events: eventGateway,
      close: closeScreenGateway,
      returns: returnsGateway,
      gains: gainsGateway,
      dividends: dividendsGateway,
      insights: insightsGateway,
      equity: equityGateway,
      accountDrafts: SqlAccountDraftStore(drafts: drafts, newId: nextId),
      payments: paymentsGateway,
      paymentDrafts: SqlPaymentDraftStore(drafts: drafts, newId: nextId),
      transfers: transfersGateway,
      transferDrafts: SqlTransferDraftStore(drafts: drafts, newId: nextId),
      inbox: inboxGateway,
      spending: spendingGateway,
      paymentsRead: paymentsReadGateway,
      repeating: repeatingGateway,
      history: historyGateway,
      home: homeGateway,
      wealth: wealthGateway,
      plan: planGateway,
      search: SqlSearchGateway(db: db, today: () => today),
      recovery: recoveryGateway,
      onRestored: onRestored,
      netWorthBridge: netWorthBridgeGateway.load,
      imports: importGateway,
      // The demo import is synthetic. The real entry mounts the platform
      // intake and keeps no password outside the dialog.
      importFiles:
          seed ? const SyntheticFileIntake() : const PlatformImportFileIntake(),
      importPasswords: seed ? MemoryImportPasswordVault() : null,
      initialLocation: initialLocation ??
          (seed
              ? const String.fromEnvironment(
                  'DEMO_ROUTE',
                  defaultValue: '/x03',
                )
              : (noAccounts ? AppRoute.welcome.path : AppRoute.home.path)),
      demoEntries: seed,
      gallery: gallery,
      mainCurrency: mainCurrency,
      onStartFromWelcome: onStartFromWelcome,
      homeMainNumber: homeMainNumber,
      onHomeMainNumberChanged: onHomeMainNumberChanged,
    );
  }
}

/// The synthetic key bytes for the demo vault. The cipher ignores them until
/// DB-A lands (PF-01); the real entry passes a Keychain-held key.
String _syntheticKey() => '00' * 32;

LocalDate _localToday() {
  final now = DateTime.now();
  return LocalDate(now.year, now.month, now.day);
}

/// A deterministic UUID v7 source for the demo rows.
final class _IdSource {
  int _value = 0;

  String next() {
    _value += 1;
    return '00000000-0000-7000-8000-${_value.toRadixString(16).padLeft(12, '0')}';
  }
}
