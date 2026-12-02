// C04 (SPEC 6.7, 9.4; DECISIONS `C04-SCOPE`): the app composition for one
// recorded investment event.
//
// One Save writes the financial event, its cash posting, the investment
// transaction and, for a first buy, the holding. The cash kind keeps the event
// out of the spending totals: a buy is a `transfer`, a sell is `saleProceeds`
// and a dividend is `income`.
library;

import 'package:decimal/decimal.dart';

import '../core/dates.dart';
import '../core/money.dart';
import '../data/db/command_repository.dart';
import '../data/repositories/accounts.dart';
import '../data/repositories/investments.dart';
import '../data/repositories/write_plan.dart';
import '../domain/investments/event_draft.dart';
import '../domain/investments/position.dart';
import '../features/investments/c04_event_models.dart';

/// The investment-account types C04 offers. A holding makes any account an
/// investment account, so an account with a holding is offered too.
const Set<String> _investmentTypes = <String>{'brokerage'};

/// SPEC 9.4 behind the C04 port.
final class SqlInvestmentEventGateway implements InvestmentEventGateway {
  SqlInvestmentEventGateway({
    required this.accounts,
    required this.investments,
    required this.commands,
    required this.today,
    required this.newId,
    required this.newOperationId,
  });

  final AccountRepository accounts;
  final InvestmentRepository investments;
  final CommandRepository commands;
  final LocalDate Function() today;
  final String Function() newId;
  final String Function() newOperationId;

  @override
  Future<EventOptions> loadOptions() async {
    final accountRows = await accounts.list();
    final securityRows = await investments.listSecurities();
    final accountIds = <String>{};
    for (final row in accountRows) {
      if (_investmentTypes.contains(row.type)) {
        accountIds.add(row.id);
        continue;
      }
      // An account that already holds a security is an investment account,
      // whatever its type.
      final held = await investments.holdingsForAccount(row.id);
      if (held.isNotEmpty) {
        accountIds.add(row.id);
      }
    }
    return EventOptions(
      accounts: <EventAccount>[
        for (final row in accountRows)
          if (accountIds.contains(row.id))
            EventAccount(
              id: row.id,
              name: row.name,
              currencyCode: row.currency,
            ),
      ],
      securities: <EventSecurity>[
        for (final row in securityRows)
          EventSecurity(
            id: row.id,
            symbol: row.symbol,
            name: row.name,
            exchange: row.exchange,
            currencyCode: row.currency,
          ),
      ],
      today: today(),
    );
  }

  @override
  Future<Decimal> heldQuantity({
    required String accountId,
    required String securityId,
    required LocalDate date,
  }) async {
    final holding = await investments.holdingFor(
      accountId: accountId,
      securityId: securityId,
    );
    if (holding == null) {
      return Decimal.zero;
    }
    final security = await investments.securityById(securityId);
    if (security == null) {
      return Decimal.zero;
    }
    final rows = await investments.transactionsForHolding(holding.id);
    final currency = Currency.of(security.currency);
    final transactions = <InvestmentTransaction>[
      for (final row in rows)
        if (_heldBefore(row.date, date))
          InvestmentTransaction(
            id: row.id,
            type: _type(row.type),
            date: LocalDate.parse(row.date),
            accountId: accountId,
            securityId: securityId,
            quantity: row.quantityDecimal.isEmpty
                ? Decimal.zero
                : Decimal.parse(row.quantityDecimal),
            currency: Currency.of(row.currency),
            price: row.priceDecimal == null
                ? null
                : Decimal.parse(row.priceDecimal!),
            amount: row.amountMinor == null
                ? null
                : Money.fromMinor(row.amountMinor!, Currency.of(row.currency)),
            fees: row.feeMinor == null
                ? null
                : Money.fromMinor(row.feeMinor!, Currency.of(row.currency)),
            tax: row.taxMinor == null
                ? null
                : Money.fromMinor(row.taxMinor!, Currency.of(row.currency)),
          ),
    ];
    if (transactions.isEmpty) {
      return Decimal.zero;
    }
    final book = buildPositions(transactions: transactions, currency: currency);
    return book.positions[securityId]?.quantity ?? Decimal.zero;
  }

  @override
  Future<void> save(InvestmentEventDraft draft) async {
    final holding = await investments.holdingFor(
      accountId: draft.accountId,
      securityId: draft.securityId,
    );
    final holdingId = holding?.id ?? newId();
    final cash = draft.cashEffect;
    final plan = investments.planRecordEvent(
      eventId: newId(),
      cashId: newId(),
      investmentTransactionId: newId(),
      holdingId: holdingId,
      accountId: draft.accountId,
      securityId: draft.securityId,
      date: draft.date.toString(),
      type: draft.type.databaseValue,
      quantityDecimal:
          draft.type.isShareEvent ? draft.quantity.toString() : null,
      priceDecimal: draft.type.isShareEvent ? draft.price.toString() : null,
      currency: draft.currency.code,
      cashMinor: cash.minor,
      cashKind: _cashKind(draft.type),
      amountMinor: draft.amount?.minor,
      feeMinor: draft.fee?.minor,
      taxMinor: draft.tax?.minor,
      eventType:
          draft.type == InvestmentEventType.dividend ? 'income' : 'investment',
      createsHolding: holding == null,
    );
    await _run(
      commandType: 'investment.event.record',
      formType: 'investmentEvent',
      plan: plan,
      resultJson: '{"event":"${draft.type.databaseValue}"}',
    );
  }

  @override
  Future<EventSecurity> createSecurity(NewSecurityDraft draft) async {
    if (!draft.isValid) {
      throw const EventError(EventErrorCode.saveFailed);
    }
    final id = newId();
    final plan = investments.planCreateSecurity(
      id: id,
      symbol: draft.symbol,
      exchange: draft.exchange,
      name: draft.name,
      currency: draft.currencyCode,
      type: draft.type,
      assetClass: draft.assetClass,
    );
    await _run(
      commandType: 'investment.security.create',
      formType: 'security',
      plan: plan,
      resultJson: '{"security":"${draft.symbol}"}',
    );
    return EventSecurity(
      id: id,
      symbol: draft.symbol,
      name: draft.name,
      exchange: draft.exchange,
      currencyCode: draft.currencyCode,
    );
  }

  Future<void> _run({
    required String commandType,
    required String formType,
    required WritePlan plan,
    required String resultJson,
  }) async {
    final operationId = newOperationId();
    await commands.prepare(
      operationId: operationId,
      commandType: commandType,
      draftId: newId(),
      formType: formType,
      payloadJson: '{"v":1}',
      payloadVersion: 1,
      codecVersion: 1,
      schemaVersion: 1,
    );
    try {
      await commands.execute(
        operationId: operationId,
        changes: plan.changes,
        effects: plan.apply,
        resultJson: resultJson,
      );
    } on Object {
      final receipt = await commands.receiptOf(operationId);
      if (receipt == null) {
        throw const EventError(EventErrorCode.saveFailed);
      }
    }
  }

  /// A buy takes cash out of the account; a sell and a dividend add it. The
  /// three words keep the event out of spending (SPEC 4.4, 6.5).
  static String _cashKind(InvestmentEventType type) => switch (type) {
        InvestmentEventType.buy => 'transfer',
        InvestmentEventType.sell => 'saleProceeds',
        InvestmentEventType.dividend => 'income',
      };

  /// A same-day event is included: the check runs before the write, so the
  /// quantity held is the one before this event.
  static bool _heldBefore(String rowDate, LocalDate date) =>
      LocalDate.parse(rowDate).compareTo(date) <= 0;

  static InvestmentTransactionType _type(String name) {
    for (final type in InvestmentTransactionType.values) {
      if (type.name == name) {
        return type;
      }
    }
    throw ArgumentError.value(name, 'type', 'Unknown transaction type');
  }
}
