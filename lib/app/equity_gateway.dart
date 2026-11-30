// P4-09 (SPEC 6.6, 9.5; SCREENS X49; flow F13): the read behind "Shares from
// work".
//
// A grant, its schedule and its events produce the Expected list, the hero
// total at today's price, the unvested shares, the tax withheld in the year
// and the share of net worth. A missing price makes the value Missing, never
// zero (SPEC 4.3). A passed date without a confirmation is not owned: it shows
// as a confirmation item, never as holdings (F13 step 1).
//
// The schedule is expanded from its RRULE with the shared recurrence rule. The
// gateway writes nothing.
library;

import 'package:decimal/decimal.dart';

import '../core/dates.dart';
import '../core/money.dart';
import '../core/percent.dart';
import '../data/repositories/equity.dart';
import '../data/repositories/investments.dart';
import '../data/repositories/occurrences.dart';
import '../data/repositories/prices.dart';
import '../domain/investments/position.dart';
import '../domain/periods/period_math.dart';
import '../domain/periods/period_range.dart';
import '../domain/wealth/equity_expected.dart';

/// One Expected vest or share purchase on X49.
final class EquityEventView {
  const EquityEventView({
    required this.date,
    required this.isPurchase,
    required this.shares,
    this.value,
  });

  final LocalDate date;

  /// True for a share purchase (an ESPP grant); false for a vest.
  final bool isPurchase;
  final Decimal shares;

  /// The value at today's price, or null when the price is Missing.
  final Money? value;
}

/// X49: the prepared shares-from-work view.
final class EquityView {
  const EquityView({
    required this.grantId,
    required this.symbol,
    required this.name,
    required this.currency,
    required this.employer,
    required this.accountName,
    required this.planKind,
    required this.unvestedShares,
    required this.upcoming,
    this.price,
    this.expectedValue,
    this.taxWithheldMinor,
    this.taxYear,
    this.heldShares,
    this.heldValue,
    this.ofNetWorth,
  });

  final String grantId;
  final String symbol;
  final String name;
  final String currency;
  final String employer;
  final String accountName;

  /// `rsu`, `espp`, `option` or `other`.
  final String planKind;

  /// The price at today's local quote, or null when Missing.
  final Money? price;

  /// Shares on every unconfirmed schedule slot (X49 "Unvested").
  final Decimal unvestedShares;

  /// The next 12 months of Expected events.
  final List<EquityEventView> upcoming;

  /// The sum of [upcoming] at today's price, or null when Missing.
  final Money? expectedValue;

  /// The tax withheld on confirmed events in [taxYear], in minor units.
  final int? taxWithheldMinor;
  final int? taxYear;

  /// The shares the holdings show now, or null when none is recorded.
  final Decimal? heldShares;
  final Money? heldValue;

  /// The share of net worth, or null when either value is Missing.
  final Percent? ofNetWorth;
}

/// X49: the prepared view, or null when the vault has no grant.
abstract interface class EquityGateway {
  Future<EquityView?> load();
}

/// The release default until the vault composition supplies the read.
final class UnavailableEquityGateway implements EquityGateway {
  const UnavailableEquityGateway();

  @override
  Future<EquityView?> load() async => null;
}

/// The inputs of one X49 read. The slots are the expanded schedule dates.
EquityView? prepareEquity({
  required EquityGrantRow? grant,
  required VestScheduleRow? schedule,
  required List<LocalDate> slots,
  required List<VestEventRow> events,
  required Money? price,
  required LocalDate today,
  Decimal? heldShares,
  int? netWorthMinor,
}) {
  if (grant == null || schedule == null) {
    return null;
  }
  final sharesPerEvent = Decimal.parse(schedule.sharesPerEventDecimal);
  final confirmedDates = <String>{
    for (final event in events)
      if (event.isConfirmed) event.date,
  };
  final upcoming = expectedEquityEvents(
    slots: slots,
    confirmedDates: confirmedDates,
    today: today,
    sharesPerEvent: sharesPerEvent,
  );
  final isPurchase = grant.type == 'espp';
  final eventViews = <EquityEventView>[
    for (final event in upcoming)
      EquityEventView(
        date: event.date,
        isPurchase: isPurchase,
        shares: event.shares,
        value: expectedEquityValue(shares: event.shares, price: price),
      ),
  ];
  final expectedTotal = expectedEquityTotal(
    shares: <Decimal>[for (final event in upcoming) event.shares],
    price: price,
  );
  var withheld = 0;
  var hasWithheld = false;
  for (final event in events) {
    final tax = event.taxWithheldMinor;
    if (!event.isConfirmed || tax == null) {
      continue;
    }
    if (LocalDate.parse(event.date).year != today.year) {
      continue;
    }
    withheld += tax;
    hasWithheld = true;
  }
  final held = heldShares;
  final heldValue = held == null || price == null
      ? null
      : expectedEquityValue(shares: held, price: price);
  Percent? ofNetWorth;
  if (heldValue != null && netWorthMinor != null && netWorthMinor > 0) {
    ofNetWorth = Percent.fromFraction(
      (Decimal.fromInt(heldValue.minor) / Decimal.fromInt(netWorthMinor))
          .toDecimal(scaleOnInfinitePrecision: 6),
    );
  }
  return EquityView(
    grantId: grant.id,
    symbol: grant.symbol,
    name: grant.securityName,
    currency: grant.currency,
    employer: grant.employer,
    accountName: grant.accountName,
    planKind: grant.type,
    price: price,
    unvestedShares: unvestedShares(
      slots: slots,
      confirmedDates: confirmedDates,
      sharesPerEvent: sharesPerEvent,
    ),
    upcoming: eventViews,
    expectedValue: expectedTotal,
    taxWithheldMinor: hasWithheld ? withheld : null,
    taxYear: today.year,
    heldShares: held,
    heldValue: heldValue,
    ofNetWorth: ofNetWorth,
  );
}

/// The authored rows as the position engine reads them.
///
/// An unknown type is skipped: the engine models the eight trade types only
/// and invents no quantity from another kind (P4-11).
List<InvestmentTransaction> _domainTransactions(
  List<InvestmentTransactionRow> rows,
  HoldingRow holding,
) {
  final out = <InvestmentTransaction>[];
  for (final row in rows) {
    InvestmentTransactionType? type;
    for (final candidate in InvestmentTransactionType.values) {
      if (candidate.name == row.type) {
        type = candidate;
        break;
      }
    }
    if (type == null) {
      continue;
    }
    final currency = Currency.of(row.currency);
    out.add(
      InvestmentTransaction(
        id: row.id,
        type: type,
        date: LocalDate.parse(row.date),
        accountId: holding.accountId,
        securityId: holding.securityId,
        quantity: Decimal.parse(row.quantityDecimal),
        currency: currency,
        price: row.priceDecimal == null
            ? null
            : Decimal.tryParse(row.priceDecimal!),
        amount: row.amountMinor == null
            ? null
            : Money.fromMinor(row.amountMinor!, currency),
        fees: row.feeMinor == null
            ? null
            : Money.fromMinor(row.feeMinor!, currency),
        tax: row.taxMinor == null
            ? null
            : Money.fromMinor(row.taxMinor!, currency),
      ),
    );
  }
  return out;
}

/// The vault-backed X49 read.
final class SqlEquityGateway implements EquityGateway {
  SqlEquityGateway({
    required EquityRepository equity,
    required InvestmentRepository investments,
    required PriceRepository prices,
    required LocalDate Function() today,
    int? Function()? netWorthMinor,
  })  : _equity = equity,
        _investments = investments,
        _prices = prices,
        _today = today,
        _netWorthMinor = netWorthMinor;

  final EquityRepository _equity;
  final InvestmentRepository _investments;
  final PriceRepository _prices;
  final LocalDate Function() _today;
  final int? Function()? _netWorthMinor;

  @override
  Future<EquityView?> load() async {
    final today = _today();
    final grants = await _equity.grants();
    if (grants.isEmpty) {
      return null;
    }
    final grant = grants.first;
    final schedules = await _equity.schedulesFor(grant.id);
    if (schedules.isEmpty) {
      return null;
    }
    final schedule = schedules.first;
    final events = await _equity.eventsFor(grant.id);
    final slots = _slots(schedule);
    final quote = await _prices.latestManualQuote(
      securityId: grant.securityId,
      asOf: today,
    );
    final currency = Currency.of(grant.currency);
    final price = quote == null
        ? null
        : Money.fromDecimal(Decimal.parse(quote.priceDecimal), currency);
    final held = await _heldShares(grant, currency);
    return prepareEquity(
      grant: grant,
      schedule: schedule,
      slots: slots,
      events: events,
      price: price,
      today: today,
      heldShares: held,
      netWorthMinor: _netWorthMinor?.call(),
    );
  }

  /// The schedule slots, bounded to the last date or four years.
  List<LocalDate> _slots(VestScheduleRow schedule) {
    final first = LocalDate.parse(schedule.firstDate);
    final last = schedule.lastDate == null
        ? addDays(first, 365 * 4)
        : LocalDate.parse(schedule.lastDate!);
    if (last.compareTo(first) < 0) {
      return const <LocalDate>[];
    }
    final slots = RecurrenceRule.parse(schedule.rrule).slotsIn(
      DateRange(first, last),
      start: first,
      end: last,
    );
    return slots.length > 500 ? slots.sublist(0, 500) : slots;
  }

  /// The shares the employer-plan account holds now, or null.
  Future<Decimal?> _heldShares(EquityGrantRow grant, Currency currency) async {
    final holdings = await _investments.holdingsForAccount(grant.accountId);
    for (final holding in holdings) {
      if (holding.securityId != grant.securityId) {
        continue;
      }
      final transactions = await _investments.transactionsForHolding(
        holding.id,
      );
      final book = buildPositions(
        transactions: _domainTransactions(transactions, holding),
        currency: currency,
      );
      return book.positions[grant.securityId]?.quantity;
    }
    return null;
  }
}
