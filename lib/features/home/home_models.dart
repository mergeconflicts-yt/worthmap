// Phase 4 (SCREENS X10; SPEC 6.1): the Home read model.
//
// Home shows one number (net worth), its 12-month line, Quick look, the next
// 30 days, this month and the footer facts. Every amount is a real read from
// the vault; a missing balance is Missing, never zero (SPEC 4.3).
library;

import '../../core/dates.dart';
import '../../core/percent.dart';
import '../plan/close_summary.dart';

/// One month-end net worth point. A null amount is a gap.
final class HomeSeriesPoint {
  const HomeSeriesPoint({required this.month, required this.amountMinor});

  final LocalDate month;
  final int? amountMinor;
}

/// One dated item in the next 30 days.
final class HomeUpcomingItem {
  const HomeUpcomingItem({
    required this.date,
    required this.name,
    required this.amountMinor,
    required this.currencyCode,
    required this.kind,
  });

  final LocalDate date;
  final String name;

  /// Null is Missing: the amount is not known yet.
  final int? amountMinor;
  final String currencyCode;
  final String kind;
}

/// One cash account in the available breakdown (SCREENS X14).
final class HomeCashAccount {
  const HomeCashAccount({
    required this.id,
    required this.name,
    this.institution,
    this.balanceMinor,
  });

  final String id;
  final String name;
  final String? institution;

  /// The balance in the main currency, or null when Missing.
  final int? balanceMinor;
}

/// The parts of this month's money that can be read today.
///
/// Needs and Wants need the category tag, which the schema does not store yet
/// (`P26-NEEDS-WANTS`); they are absent here.
final class HomeIncomeSplit {
  const HomeIncomeSplit({
    required this.moneyInMinor,
    required this.needsMinor,
    required this.wantsMinor,
    required this.unclassifiedMinor,
    required this.investedMinor,
    required this.inCashMinor,
    required this.currencyCode,
  });

  final int moneyInMinor;
  final int needsMinor;
  final int wantsMinor;
  final int unclassifiedMinor;
  final int investedMinor;
  final int inCashMinor;
  final String currencyCode;
}

/// The net worth target: the amount and the date, plus the share reached.
///
/// SPEC 13.2: the target measures net worth and assigns no money. The share is
/// null when net worth is Missing or the target is zero, so no bar is drawn.
final class HomeNetWorthTarget {
  const HomeNetWorthTarget({
    required this.amountMinor,
    required this.date,
    required this.share,
  });

  final int amountMinor;
  final LocalDate date;

  /// The reached share in percentage points. Null is not available.
  final Percent? share;
}

/// The Home screen summary.
final class HomeSummary {
  const HomeSummary({
    required this.currencyCode,
    required this.month,
    required this.monthDay,
    required this.monthDays,
    required this.inboxCount,
    required this.repeatingCount,
    required this.accountCount,
    required this.netWorthSeries,
    required this.upcoming,
    this.netWorthMinor,
    this.netWorthChangeMinor,
    this.netWorthTarget,
    this.cashMinor,
    this.cardOwedMinor,
    this.cardName,
    this.cardAccountId,
    this.investmentsMinor,
    this.investmentsTodayMinor,
    this.subscriptionsMonthlyMinor,
    this.moneyInMinor,
    this.spentMinor,
    this.limitMinor,
    this.used,
    this.monthGone,
    this.incomeSplit,
    this.cashAccounts = const <HomeCashAccount>[],
    this.closeMonth,
    this.closeSaved = false,
    this.monthSummary,
  });

  final String currencyCode;

  /// The first day of the budget month.
  final LocalDate month;

  /// Null is Missing: no balance anchor covers the account.
  final int? netWorthMinor;

  /// The change from the first known point to the last, over 12 months.
  final int? netWorthChangeMinor;

  /// The owner's net worth target. Null when no target exists (v1: goals
  /// record G09 is not shipped; the line stays absent).
  final HomeNetWorthTarget? netWorthTarget;
  final List<HomeSeriesPoint> netWorthSeries;
  final int? cashMinor;
  final int? cardOwedMinor;

  /// The name of the one card the bill belongs to. Null when there is no card
  /// or more than one.
  final String? cardName;

  /// The one card's account id, so the bill tile opens its detail. Null with
  /// no card or more than one.
  final String? cardAccountId;

  final int? investmentsMinor;

  /// The change in the investments value today. Null when it is not read.
  final int? investmentsTodayMinor;

  final int? subscriptionsMonthlyMinor;
  final int? moneyInMinor;
  final int? spentMinor;
  final int? limitMinor;
  final Percent? used;
  final Percent? monthGone;
  final int monthDay;
  final int monthDays;
  final int inboxCount;
  final int repeatingCount;
  final int accountCount;
  final List<HomeUpcomingItem> upcoming;
  final HomeIncomeSplit? incomeSplit;

  /// SCREENS X14: the accounts marked as cash you can use.
  final List<HomeCashAccount> cashAccounts;

  /// The month the close row names, or null when the close read is absent.
  final LocalDate? closeMonth;

  /// True when a saved close revision exists for [closeMonth]. The row then
  /// names the private snapshot instead (DECISIONS `CLOSE-HOME-ROW`).
  final bool closeSaved;

  /// X11: the close month's summary, read only in the first days of a month.
  /// Null outside that window or when the read is unavailable.
  final MonthSummary? monthSummary;

  /// X11: true in the first seven days of a month, when Home shows the close
  /// month first (SCREENS X11).
  bool get firstDays => monthDay <= 7;
}

/// The payment total due in the read window: the sum of the negative upcoming
/// amounts. Null when an amount is Missing, because the total is then unknown
/// (SPEC 4.3). A positive upcoming amount is money in and is not due.
int? homeDueMinor(HomeSummary summary) {
  var total = 0;
  for (final item in summary.upcoming) {
    final amount = item.amountMinor;
    if (amount == null) {
      return null;
    }
    if (amount < 0) {
      total += amount;
    }
  }
  return total;
}

/// SPEC 4.4: available until [date] = cash you can use less the payments due in
/// the read window. Null when either part is Missing.
int? homeAvailableMinor(HomeSummary summary) {
  final cash = summary.cashMinor;
  final due = homeDueMinor(summary);
  if (cash == null || due == null) {
    return null;
  }
  return cash + due;
}

/// The Home data port. Reads only.
abstract interface class HomeGateway {
  Future<HomeSummary> load();
}

/// The placeholder port before the composition mounts the vault.
final class UnavailableHomeGateway implements HomeGateway {
  const UnavailableHomeGateway();

  @override
  Future<HomeSummary> load() async => throw StateError('home-not-wired');
}
