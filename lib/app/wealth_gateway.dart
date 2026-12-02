// Phase 4 (SCREENS X40): the Wealth composition.
//
// Reads come from the P14 account balances. The gateway writes nothing and
// formats no money (AGENTS 6.4). A point before an account's anchor is
// Missing, so a 5Y change is Missing until the history covers it.
library;

import 'dart:convert';

import 'package:decimal/decimal.dart';

import '../core/dates.dart';
import '../core/money.dart';
import '../data/repositories/accounts.dart';
import '../data/repositories/inbox.dart';
import '../domain/loans/loan_schedule.dart';
import '../domain/numbers/net_worth_target.dart';
import '../domain/numbers/wealth_change.dart';
import '../domain/periods/budget_month.dart';
import '../domain/periods/period_math.dart';
import '../features/wealth/wealth_models.dart';

/// The account repository behind [WealthGateway].
final class SqlWealthGateway implements WealthGateway {
  SqlWealthGateway({
    required this.accounts,
    required this.inbox,
    required this.today,
    this.currencyCode = 'USD',
    this.targetMinor,
    this.targetDate,
    this.unvestedMinor,
    this.owedToYouMinor,
    this.dividendsMinor,
  });

  final AccountRepository accounts;
  final InboxRepository inbox;
  final LocalDate Function() today;
  final String currencyCode;

  /// Synthetic demo values for "Not in net worth". The release path passes
  /// none, so the rows stay out until records exist.
  final int? unvestedMinor;
  final int? owedToYouMinor;
  final int? dividendsMinor;

  /// The owner's target. Null in v1 until the goals record ships (G09).
  final int? targetMinor;
  final LocalDate? targetDate;

  @override
  Future<WealthView> load(WealthPeriod period, {LocalDate? asOf}) async {
    final date = asOf ?? today();
    final rows = await accounts.list();
    final points = <WealthPoint>[];
    for (final pointDate in await _dates(period, date)) {
      points.add(await _point(rows, pointDate));
    }

    var own = 0;
    var owe = 0;
    var ownMissing = false;
    var oweMissing = false;
    final ownTypes = <WealthTypeKind, _TypeGroup>{};
    final oweTypes = <WealthTypeKind, _TypeGroup>{};
    for (final account in rows) {
      if (!account.includeInNetWorth) {
        continue;
      }
      final balance = await accounts.balanceAt(
        accountId: account.id,
        asOf: date.toString(),
      );
      final minor = switch (balance) {
        KnownBalance(:final amount) => amount.minor,
        MissingBalance() => null,
      };
      if (account.isLiability) {
        if (minor == null) {
          oweMissing = true;
        } else {
          owe += -minor;
        }
        final kind = _oweKind(account.type);
        if (kind != null) {
          oweTypes
              .putIfAbsent(kind, () => _TypeGroup(kind))
              .add(account, minor == null ? null : -minor);
        }
      } else {
        if (minor == null) {
          ownMissing = true;
        } else {
          own += minor;
        }
        final kind = _ownKind(account.type, account.isLiquid);
        if (kind != null) {
          ownTypes
              .putIfAbsent(kind, () => _TypeGroup(kind))
              .add(account, minor);
        }
      }
    }
    for (final group in <WealthTypeKind, _TypeGroup>{
      ...ownTypes,
      ...oweTypes,
    }.values) {
      await _readFactGroup(accounts, group, date);
    }
    final last = points.isEmpty ? null : points.last.netWorthMinor;
    // MAX uses the earliest known reading; the other periods use their own
    // start, so a short history stays Missing (SCREENS X40 5Y).
    int? first;
    if (period == WealthPeriod.max) {
      for (final point in points) {
        if (point.netWorthMinor != null) {
          first = point.netWorthMinor;
          break;
        }
      }
    } else {
      first = points.isEmpty ? null : points.first.netWorthMinor;
    }

    final targetMinorNow = targetMinor;
    final targetDateNow = targetDate;
    final target = targetMinorNow == null || targetDateNow == null
        ? null
        : WealthTarget(
            amountMinor: targetMinorNow,
            date: targetDateNow,
            share: netWorthTargetShare(
              current: last == null
                  ? null
                  : Money.fromMinor(last, Currency.of(currencyCode)),
              target: Money.fromMinor(
                targetMinorNow,
                Currency.of(currencyCode),
              ),
            ),
          );

    return WealthView(
      currencyCode: currencyCode,
      today: date,
      period: period,
      netWorthMinor: last,
      changeMinor: wealthChangeMinor(startMinor: first, endMinor: last),
      changeShare: wealthChangeShare(startMinor: first, endMinor: last),
      points: points,
      ownMinor: ownMissing ? null : own,
      oweMinor: oweMissing ? null : owe,
      ownTypes: <WealthType>[
        for (final group in ownTypes.values) group.toType(),
      ],
      oweTypes: <WealthType>[
        for (final group in oweTypes.values) group.toType(),
      ],
      accountCount: rows.length,
      inboxCount: await inbox.pendingCount(),
      target: target,
      unvestedMinor: unvestedMinor,
      owedToYouMinor: owedToYouMinor,
      dividendsMinor: dividendsMinor,
    );
  }

  Future<WealthPoint> _point(
    List<AccountRow> rows,
    LocalDate date,
  ) async {
    var netWorth = 0;
    var netWorthMissing = false;
    var cash = 0;
    var cashMissing = false;
    var investments = 0;
    var investmentsMissing = false;
    for (final account in rows) {
      final balance = await accounts.balanceAt(
        accountId: account.id,
        asOf: date.toString(),
      );
      final minor = switch (balance) {
        KnownBalance(:final amount) => amount.minor,
        MissingBalance() => null,
      };
      if (account.includeInNetWorth) {
        if (minor == null) {
          netWorthMissing = true;
        } else {
          netWorth += minor;
        }
      }
      if (account.isLiquid) {
        if (minor == null) {
          cashMissing = true;
        } else {
          cash += minor;
        }
      } else if (!account.isLiability && account.includeInNetWorth) {
        if (minor == null) {
          investmentsMissing = true;
        } else {
          investments += minor;
        }
      }
    }
    return WealthPoint(
      date: date,
      netWorthMinor: netWorthMissing ? null : netWorth,
      investmentsMinor: investmentsMissing ? null : investments,
      cashMinor: cashMissing ? null : cash,
    );
  }

  /// The dates of the selected period, oldest first.
  ///
  /// 1D, 1W and 1M are rolling days (SCREENS X40: 1M is 30 days). 1Y and 5Y
  /// use month ends. MAX starts at the first anchor month. Every period ends
  /// at today, never at a future date.
  Future<List<LocalDate>> _dates(WealthPeriod period, LocalDate today) async {
    switch (period) {
      case WealthPeriod.oneDay:
        return <LocalDate>[addDays(today, -1), today];
      case WealthPeriod.oneWeek:
        return <LocalDate>[for (var i = 7; i >= 0; i--) addDays(today, -i)];
      case WealthPeriod.oneMonth:
        return <LocalDate>[for (var i = 30; i >= 0; i--) addDays(today, -i)];
      case WealthPeriod.oneYear:
        return _monthEnds(today, 12);
      case WealthPeriod.fiveYears:
        return _monthEnds(today, 60);
      case WealthPeriod.max:
        final raw = await accounts.firstAnchorDate();
        final anchor = raw == null ? null : LocalDate.tryParse(raw);
        if (anchor == null) {
          return <LocalDate>[today];
        }
        final monthStart = LocalDate(today.year, today.month, 1);
        final start = LocalDate(anchor.year, anchor.month, 1);
        var months = 0;
        var cursor = start;
        while (cursor.compareTo(monthStart) < 0) {
          months++;
          cursor = addMonths(cursor, 1);
        }
        return _monthEnds(today, months);
    }
  }

  List<LocalDate> _monthEnds(LocalDate today, int months) {
    final monthStart = LocalDate(today.year, today.month, 1);
    return <LocalDate>[
      for (var i = months; i >= 1; i--)
        BudgetMonth.containing(addMonths(monthStart, -i)).end,
      today,
    ];
  }
}

/// One type of the own or owe grid while it is being summed.
final class _TypeGroup {
  _TypeGroup(this.kind);

  final WealthTypeKind kind;
  final List<AccountRow> accounts = <AccountRow>[];
  int total = 0;
  int count = 0;
  bool missing = false;
  WealthFact? fact;

  void add(AccountRow account, int? amountMinor) {
    accounts.add(account);
    count++;
    if (amountMinor == null) {
      missing = true;
    } else {
      total += amountMinor;
    }
  }

  WealthType toType() => WealthType(
        kind: kind,
        amountMinor: missing ? null : total,
        count: count,
        fact: fact ?? WealthFact(WealthFactKind.accounts, count: count),
        accountId: count == 1 ? accounts.single.id : null,
      );
}

/// SCREENS X40: the own tile of a stored account type.
WealthTypeKind? _ownKind(String type, bool liquid) {
  if (liquid) {
    return WealthTypeKind.cash;
  }
  return switch (type) {
    'bank' || 'cash' || 'wallet' => WealthTypeKind.cash,
    'brokerage' ||
    'privateFund' ||
    'privateShares' =>
      WealthTypeKind.investments,
    'preciousMetal' => WealthTypeKind.gold,
    'pension' => WealthTypeKind.retirement,
    'deposit' => WealthTypeKind.deposits,
    'property' => WealthTypeKind.property,
    'vehicle' => WealthTypeKind.car,
    'moneyLent' ||
    'other' ||
    'collectible' ||
    'insuranceCashValue' =>
      WealthTypeKind.other,
    _ => null,
  };
}

/// SCREENS X40: the owe tile of a stored account type.
WealthTypeKind? _oweKind(String type) => switch (type) {
      'loan' => WealthTypeKind.loan,
      'card' || 'paylater' => WealthTypeKind.card,
      'moneyBorrowed' || 'taxDue' => WealthTypeKind.other,
      _ => null,
    };

/// Reads the one fact line of a type: an estimate, a maturity, a due date or
/// the number of payments left.
Future<void> _readFactGroup(
  AccountRepository accounts,
  _TypeGroup group,
  LocalDate date,
) async {
  if (group.count != 1) {
    return;
  }
  final account = group.accounts.single;
  switch (group.kind) {
    case WealthTypeKind.retirement:
    case WealthTypeKind.car:
    case WealthTypeKind.deposits:
      final rule = await accounts.ruleFor(account.id);
      if (rule == null) {
        return;
      }
      if (group.kind == WealthTypeKind.deposits) {
        final maturity = _maturityOf(rule.parametersJson);
        group.fact = maturity == null
            ? const WealthFact(WealthFactKind.estimated)
            : WealthFact(WealthFactKind.estimatedOn, date: maturity);
        return;
      }
      group.fact = const WealthFact(WealthFactKind.estimated);
    case WealthTypeKind.loan:
      final details = await accounts.loanDetailsFor(account.id);
      final balance = await accounts.balanceAt(
        accountId: account.id,
        asOf: date.toString(),
      );
      if (details == null || balance is! KnownBalance) {
        return;
      }
      final schedule = buildLoanSchedule(
        balance: Money.fromMinor(
          balance.amount.minor.abs(),
          balance.amount.currency,
        ),
        from: date,
        emiDay: details.emiDay,
        emi: Money.fromMinor(details.emiMinor, balance.amount.currency),
        annualRate: Decimal.parse(details.rateDecimal),
      );
      group.fact = WealthFact(
        WealthFactKind.paymentsLeft,
        count: schedule.entries.length,
      );
    case WealthTypeKind.card:
      final statement = await accounts.latestCardStatement(account.id);
      final due = statement == null
          ? null
          : LocalDate.tryParse(
              statement.dueDate,
            );
      if (due != null) {
        group.fact = WealthFact(WealthFactKind.dueOn, date: due);
      }
    case WealthTypeKind.cash:
    case WealthTypeKind.investments:
    case WealthTypeKind.gold:
    case WealthTypeKind.bonds:
    case WealthTypeKind.property:
    case WealthTypeKind.other:
      return;
  }
}

LocalDate? _maturityOf(String parametersJson) {
  try {
    final decoded = jsonDecode(parametersJson);
    if (decoded is! Map<String, Object?>) {
      return null;
    }
    final text = decoded['maturity'] as String?;
    return text == null ? null : LocalDate.tryParse(text);
  } on Object {
    return null;
  }
}
