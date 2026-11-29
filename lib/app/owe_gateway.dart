// X46 (SPEC 6.6, 9.2; SCREENS X46; flow F10): the What you owe composition.
//
// It reads the liability accounts, their loan and card details, the newest
// card statement, the fees recorded this year and the month's money in. It
// writes nothing and logs nothing (AGENTS 2.6).
library;

import '../core/dates.dart';
import '../data/repositories/accounts.dart';
import '../data/repositories/payments_read.dart';
import '../domain/periods/period_math.dart';
import '../features/plan/cash_flow_models.dart';
import '../features/spending/spending_models.dart';
import '../features/wealth/owe_models.dart';

final class SqlOweGateway implements OweGateway {
  SqlOweGateway({
    required this.accounts,
    required this.payments,
    required this.today,
    this.cashFlow,
    this.spending,
    this.currencyCode = 'USD',
  });

  final AccountRepository accounts;
  final PaymentReadRepository payments;
  final LocalDate Function() today;
  final CashFlowGateway? cashFlow;
  final SpendingGateway? spending;
  final String currencyCode;

  @override
  Future<OweView> load() async {
    final date = today();
    final rows = await accounts.list();
    final liabilities = <AccountRow>[
      for (final row in rows)
        if (row.isLiability) row,
    ];

    final yearStart = LocalDate(date.year, 1, 1);
    final loans = <LoanOwe>[];
    final cards = <CardOwe>[];
    final others = <String>[];
    var total = 0;
    var totalMissing = false;
    var paymentsPerMonth = 0;
    var paymentsMissing = false;

    for (final row in liabilities) {
      final balance = await accounts.findById(
        id: row.id,
        asOf: date.toString(),
      );
      final minor = switch (balance?.balance) {
        KnownBalance(:final amount) => amount.minor,
        MissingBalance() => null,
        null => null,
      };
      if (minor == null) {
        totalMissing = true;
      } else {
        total += -minor;
      }
      final details = await accounts.loanDetailsFor(row.id);
      if (details != null) {
        final endDate = details.endDate == null
            ? null
            : LocalDate.tryParse(details.endDate!);
        loans.add(
          LoanOwe(
            id: row.id,
            name: row.name,
            institution: row.institution,
            leftMinor: minor == null ? null : -minor,
            borrowedMinor: details.originalMinor,
            emiMinor: details.emiMinor,
            emiDay: details.emiDay,
            rateText: details.rateDecimal,
            rateType: details.rateType,
            endDate: endDate,
            payingAccountName: await _accountName(details.payingAccountId),
            payingAccountId: details.payingAccountId,
            prepayment: details.prepaymentRule,
          ),
        );
        paymentsPerMonth += details.emiMinor;
        continue;
      }
      final cardDetails = await accounts.cardDetailsFor(row.id);
      if (cardDetails != null) {
        final statement = await accounts.latestCardStatement(row.id);
        final dueDate =
            statement == null ? null : LocalDate.tryParse(statement.dueDate);
        final closeDate =
            statement == null ? null : LocalDate.tryParse(statement.closeDate);
        final full = statement?.fullAmountMinor;
        final newSpending = closeDate == null
            ? null
            : await payments.spendingTotal(
                accountId: row.id,
                from: addDays(closeDate, 1).toString(),
                to: date.toString(),
                currency: currencyCode,
              );
        final cardFees = await payments.feeTotal(
          from: yearStart.toString(),
          to: date.toString(),
          currency: currencyCode,
          accountId: row.id,
        );
        if (full == null && (minor ?? 0) == 0) {
          // A paid-off card has no monthly payment.
        } else if (full == null) {
          paymentsMissing = true;
        } else {
          paymentsPerMonth += full;
        }
        cards.add(
          CardOwe(
            id: row.id,
            name: row.name,
            institution: row.institution,
            balanceMinor: minor == null ? null : -minor,
            limitMinor: cardDetails.creditLimitMinor,
            fullAmountMinor: full,
            minimumMinor: statement?.minimumMinor,
            dueDate: dueDate,
            statementCloseDate: closeDate,
            newSpendingMinor: newSpending,
            feesYearMinor: cardFees,
            annualFeeMinor: cardDetails.annualFeeMinor,
            annualFeeDate: cardDetails.annualFeeDate == null
                ? null
                : LocalDate.tryParse(cardDetails.annualFeeDate!),
            payingAccountName: await _accountName(cardDetails.payingAccountId),
            payingAccountId: cardDetails.payingAccountId,
            payingAccountAfterMinor: await _after(
              cardDetails.payingAccountId,
              dueDate,
            ),
          ),
        );
        continue;
      }
      others.add(row.name);
    }

    final fees = await payments.feeTotal(
      from: yearStart.toString(),
      to: date.toString(),
      currency: currencyCode,
    );
    final moneyIn = await _moneyIn();

    return OweView(
      currencyCode: currencyCode,
      today: date,
      loans: loans,
      cards: cards,
      totalMinor: totalMissing ? null : total,
      otherCount: others.length,
      otherNames: others,
      paymentsPerMonthMinor: paymentsMissing ? null : paymentsPerMonth,
      moneyInMonthMinor: moneyIn,
      feesYearMinor: fees,
    );
  }

  @override
  Future<LoanOwe?> loadLoan(String id) async {
    final view = await load();
    for (final loan in view.loans) {
      if (loan.id == id) {
        return loan;
      }
    }
    return null;
  }

  @override
  Future<CardDetailView?> loadCard(String id) async {
    final view = await load();
    CardOwe? card;
    for (final item in view.cards) {
      if (item.id == id) {
        card = item;
      }
    }
    if (card == null) {
      return null;
    }
    final rows = await payments.recentForAccount(
      accountId: id,
      from: addDays(view.today, -60).toString(),
      to: view.today.toString(),
    );
    return CardDetailView(
      card: card,
      today: view.today,
      recent: <CardRecentPayment>[
        for (final row in rows)
          CardRecentPayment(
            id: row.id,
            date: LocalDate.tryParse(row.date) ?? view.today,
            amountMinor: row.amountMinor,
            currencyCode: row.currency,
            merchantName: row.merchantName,
            categoryName: row.categoryName,
          ),
      ],
    );
  }

  Future<String?> _accountName(String? accountId) async {
    if (accountId == null) {
      return null;
    }
    final rows = await accounts.list();
    for (final row in rows) {
      if (row.id == accountId) {
        return row.name;
      }
    }
    return null;
  }

  /// The paying account's balance after the statement date, from the cash
  /// flow forecast (SPEC 4.8). Null when it cannot be known.
  Future<int?> _after(String? accountId, LocalDate? dueDate) async {
    final flow = cashFlow;
    if (accountId == null || dueDate == null || flow == null) {
      return null;
    }
    final view = await flow.load(accountId: accountId);
    if (view == null) {
      return null;
    }
    int? balance = view.forecast.opening?.minor;
    for (final point in view.forecast.points) {
      if (point.date.compareTo(dueDate) > 0) {
        break;
      }
      balance = point.balance?.minor;
    }
    return balance;
  }

  Future<int?> _moneyIn() async {
    final gateway = spending;
    if (gateway == null) {
      return null;
    }
    try {
      final view = await gateway.loadMoneyIn(SpendingPeriod.month);
      return view.amountMinor;
    } on Object {
      return null;
    }
  }
}
