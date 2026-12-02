// C04 (SPEC 6.7, 9.4; DECISIONS `C04-SCOPE`): the gateway that records one
// event.
//
// A purchase writes one event, its cash posting and the holding; the held
// quantity read follows the purchases and sales; a dividend is income.

import 'package:contour/app/investment_event_gateway.dart';
import 'package:contour/core/dates.dart';
import 'package:contour/core/money.dart';
import 'package:contour/data/db/db.dart';
import 'package:contour/data/repositories/accounts.dart';
import 'package:contour/data/repositories/investments.dart';
import 'package:contour/domain/investments/event_draft.dart';
import 'package:contour/features/investments/c04_event_models.dart';
import 'package:decimal/decimal.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';

const String _account = '00000000-0000-7000-8000-0000000000a1';

String _id(int n) =>
    '00000000-0000-7000-8000-${n.toRadixString(16).padLeft(12, '0')}';

void main() {
  late Vault vault;
  late CommandRepository commands;
  late InvestmentRepository investments;
  late SqlInvestmentEventGateway gateway;
  var nowMs = 1700000000000;
  var nextId = 600;

  setUp(() async {
    vault = await Vault.openInMemory(
      cipher: const UnverifiedOpenCipher(),
      keySource: () => 'ff' * 32,
      dbEpochFactory: () => '00000000-0000-7000-8000-000000000001',
    );
    commands = CommandRepository(
      db: vault.database,
      clockUtc: () => DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true),
      newOperationId: () => _id(900 + nextId++),
    );
    investments = InvestmentRepository(
      db: vault.database,
      clockUtc: () => DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true),
    );
    gateway = SqlInvestmentEventGateway(
      accounts: AccountRepository(
        db: vault.database,
        clockUtc: () => DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true),
      ),
      investments: investments,
      commands: commands,
      today: () => LocalDate(2026, 12, 2),
      newId: () => _id(nextId++),
      newOperationId: () => _id(900 + nextId++),
    );
    await vault.database.customStatement(
      "INSERT INTO currencies (code, minor_digits) VALUES ('USD', 2)",
    );
    await vault.database.customStatement(
      'INSERT INTO accounts (id, created_at, updated_at, deleted_at, '
      'revision, name, type, currency, institution, is_liability, is_liquid, '
      'include_in_net_worth, archived) '
      "VALUES (?, ?, ?, NULL, 1, 'Brokerage', 'brokerage', 'USD', NULL, 0, 0, "
      '1, 0)',
      [_account, nowMs, nowMs],
    );
    final securityId = _id(nextId++);
    final plan = investments.planCreateSecurity(
      id: securityId,
      symbol: 'NVDA',
      exchange: 'Nasdaq',
      name: 'NVIDIA',
      currency: 'USD',
      type: 'stock',
      assetClass: 'stocks',
    );
    final operationId = _id(900 + nextId++);
    await commands.prepare(
      operationId: operationId,
      commandType: 'investment.seed',
      draftId: _id(900 + nextId++),
      formType: 'investment',
      payloadJson: '{"v":1}',
      payloadVersion: 1,
      codecVersion: 1,
      schemaVersion: 1,
    );
    await commands.execute(
      operationId: operationId,
      changes: plan.changes,
      effects: plan.apply,
      resultJson: '{}',
    );
    _security = securityId;
  });

  tearDown(() async {
    await commands.dispose();
    await vault.close();
  });

  test('options offer the brokerage account and the security', () async {
    final options = await gateway.loadOptions();
    expect(options.accounts.single.name, 'Brokerage');
    expect(options.securities.single.symbol, 'NVDA');
    expect(options.today, LocalDate(2026, 12, 2));
  });

  test('a purchase writes the rows and the held quantity follows', () async {
    await gateway.save(
      InvestmentEventDraft(
        type: InvestmentEventType.buy,
        accountId: _account,
        securityId: _security,
        currency: Currency.usd,
        date: LocalDate(2026, 11, 20),
        quantity: Decimal.fromInt(10),
        price: Decimal.fromInt(100),
        fee: Money.fromMinor(100, Currency.usd),
      ),
    );

    final investment = await vault.database
        .customSelect(
          'SELECT type, quantity_decimal, price_decimal, fee_minor '
          'FROM investment_transactions WHERE deleted_at IS NULL',
        )
        .getSingle();
    expect(investment.data['type'], 'buy');
    expect(investment.data['quantity_decimal'], '10');
    expect(investment.data['price_decimal'], '100');
    expect(investment.data['fee_minor'], 100);

    final cash = await vault.database
        .customSelect(
          'SELECT amount_minor, kind FROM transactions WHERE deleted_at IS NULL',
        )
        .getSingle();
    expect(cash.data['amount_minor'], -100100);
    expect(cash.data['kind'], 'transfer');

    final held = await gateway.heldQuantity(
      accountId: _account,
      securityId: _security,
      date: LocalDate(2026, 11, 25),
    );
    expect(held, Decimal.fromInt(10));

    // After a sale of 4 the held quantity is 6.
    await gateway.save(
      InvestmentEventDraft(
        type: InvestmentEventType.sell,
        accountId: _account,
        securityId: _security,
        currency: Currency.usd,
        date: LocalDate(2026, 11, 26),
        quantity: Decimal.fromInt(4),
        price: Decimal.fromInt(110),
      ),
    );
    final after = await gateway.heldQuantity(
      accountId: _account,
      securityId: _security,
      date: LocalDate(2026, 11, 27),
    );
    expect(after, Decimal.fromInt(6));
  });

  test('a dividend writes an income event and income cash', () async {
    await gateway.save(
      InvestmentEventDraft(
        type: InvestmentEventType.dividend,
        accountId: _account,
        securityId: _security,
        currency: Currency.usd,
        date: LocalDate(2026, 11, 20),
        quantity: Decimal.zero,
        amount: Money.fromMinor(5000, Currency.usd),
        tax: Money.fromMinor(750, Currency.usd),
      ),
    );

    final event = await vault.database
        .customSelect(
          'SELECT event_type FROM financial_events WHERE deleted_at IS NULL',
        )
        .getSingle();
    expect(event.data['event_type'], 'income');

    final cash = await vault.database
        .customSelect(
          'SELECT amount_minor, kind FROM transactions WHERE deleted_at IS NULL',
        )
        .getSingle();
    expect(cash.data['amount_minor'], 4250);
    expect(cash.data['kind'], 'income');

    final investment = await vault.database
        .customSelect(
          'SELECT type, quantity_decimal, amount_minor, tax_minor '
          'FROM investment_transactions WHERE deleted_at IS NULL',
        )
        .getSingle();
    expect(investment.data['type'], 'dividend');
    expect(investment.data['quantity_decimal'], isNull);
    expect(investment.data['amount_minor'], 5000);
    expect(investment.data['tax_minor'], 750);
  });

  test('a new security is written and offered', () async {
    final created = await gateway.createSecurity(
      const NewSecurityDraft(
        symbol: 'AAPL',
        name: 'Apple',
        exchange: 'Nasdaq',
        currencyCode: 'USD',
        type: 'stock',
        assetClass: 'stocks',
      ),
    );

    final row = await vault.database.customSelect(
      'SELECT symbol, exchange, name, currency, type, asset_class '
      'FROM securities WHERE id = ?',
      variables: [Variable(created.id)],
    ).getSingle();
    expect(row.data['symbol'], 'AAPL');
    expect(row.data['exchange'], 'Nasdaq');
    expect(row.data['name'], 'Apple');
    expect(row.data['type'], 'stock');
    expect(row.data['asset_class'], 'stocks');

    final options = await gateway.loadOptions();
    expect(
      options.securities.map((EventSecurity s) => s.symbol),
      contains('AAPL'),
    );
  });

  test('an incomplete new security writes nothing', () async {
    await expectLater(
      gateway.createSecurity(
        const NewSecurityDraft(
          symbol: 'AAPL',
          name: '',
          exchange: 'Nasdaq',
          currencyCode: 'USD',
          type: 'stock',
          assetClass: 'stocks',
        ),
      ),
      throwsA(isA<EventError>()),
    );
    final count = await vault.database
        .customSelect(
          'SELECT count(*) AS n FROM securities',
        )
        .getSingle();
    expect(count.data['n'], 1);
  });
}

String _security = '';
