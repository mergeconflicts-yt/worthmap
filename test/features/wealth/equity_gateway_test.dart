// P4-09 (SPEC 6.6, 9.5; SCREENS X49): the shares-from-work read.
//
// The fixture is the X49 reference: NVDA, 20 shares a vest at $197.47, one
// confirmed August vest with $2,960 withheld, 158 shares held. A missing price
// makes the value Missing; a passed date without a confirmation stays out of
// the upcoming list.

import 'package:contour/app/equity_gateway.dart';
import 'package:contour/core/dates.dart';
import 'package:contour/core/money.dart';
import 'package:contour/data/repositories/equity.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

const EquityGrantRow _grant = EquityGrantRow(
  id: 'g1',
  accountId: 'a1',
  accountName: 'Employer plan',
  employer: 'NVIDIA',
  securityId: 's1',
  symbol: 'NVDA',
  securityName: 'NVIDIA Corporation',
  currency: 'USD',
  type: 'rsu',
  grantDate: '2023-02-15',
  totalSharesDecimal: '240',
);

const VestScheduleRow _schedule = VestScheduleRow(
  id: 'v1',
  grantId: 'g1',
  rrule: 'FREQ=MONTHLY;INTERVAL=3;BYMONTHDAY=15',
  sharesPerEventDecimal: '20',
  firstDate: '2026-08-15',
  lastDate: '2027-08-15',
  taxWithholdingMethod: 'sellToCover',
);

const VestEventRow _august = VestEventRow(
  id: 'e1',
  grantId: 'g1',
  date: '2026-08-15',
  sharesExpectedDecimal: '20',
  sharesReceivedDecimal: '20',
  currency: 'USD',
  status: 'confirmed',
  taxWithheldMinor: 296000,
);

void main() {
  final today = LocalDate(2026, 11, 3);
  final slots = <LocalDate>[
    LocalDate(2026, 8, 15),
    LocalDate(2026, 11, 15),
    LocalDate(2027, 2, 15),
    LocalDate(2027, 5, 15),
    LocalDate(2027, 8, 15),
  ];
  final price = Money.fromMinor(19747, Currency.usd);

  test('the view shows the Expected events and the facts', () {
    final view = prepareEquity(
      grant: _grant,
      schedule: _schedule,
      slots: slots,
      events: const <VestEventRow>[_august],
      price: price,
      today: today,
      heldShares: Decimal.parse('158'),
      netWorthMinor: 18782200,
    );

    expect(view, isNotNull);
    expect(view!.symbol, 'NVDA');
    expect(view.upcoming, hasLength(4));
    expect(view.upcoming.first.date, LocalDate(2026, 11, 15));
    expect(view.upcoming.first.value, Money.fromMinor(394940, Currency.usd));
    expect(view.expectedValue, Money.fromMinor(1579760, Currency.usd));
    expect(view.unvestedShares, Decimal.parse('80'));
    expect(view.taxWithheldMinor, 296000);
    expect(view.taxYear, 2026);
    expect(view.heldShares, Decimal.parse('158'));
    expect(view.heldValue, Money.fromMinor(3120026, Currency.usd));
    expect(view.ofNetWorth, isNotNull);
  });

  test('a missing price makes every value Missing', () {
    final view = prepareEquity(
      grant: _grant,
      schedule: _schedule,
      slots: slots,
      events: const <VestEventRow>[_august],
      price: null,
      today: today,
      heldShares: Decimal.parse('158'),
      netWorthMinor: 18782200,
    );

    expect(view, isNotNull);
    expect(view!.expectedValue, isNull);
    expect(view.upcoming.first.value, isNull);
    expect(view.heldValue, isNull);
    expect(view.ofNetWorth, isNull);
    expect(view.unvestedShares, Decimal.parse('80'));
  });

  test('an espp grant labels its events as share purchases', () {
    final view = prepareEquity(
      grant: EquityGrantRow(
        id: _grant.id,
        accountId: _grant.accountId,
        accountName: _grant.accountName,
        employer: _grant.employer,
        securityId: _grant.securityId,
        symbol: _grant.symbol,
        securityName: _grant.securityName,
        currency: _grant.currency,
        type: 'espp',
        grantDate: _grant.grantDate,
        totalSharesDecimal: _grant.totalSharesDecimal,
      ),
      schedule: _schedule,
      slots: slots,
      events: const <VestEventRow>[_august],
      price: price,
      today: today,
    );

    expect(view!.upcoming.first.isPurchase, isTrue);
  });

  test('no grant or no schedule gives no view', () {
    expect(
      prepareEquity(
        grant: null,
        schedule: _schedule,
        slots: slots,
        events: const <VestEventRow>[],
        price: price,
        today: today,
      ),
      isNull,
    );
    expect(
      prepareEquity(
        grant: _grant,
        schedule: null,
        slots: slots,
        events: const <VestEventRow>[],
        price: price,
        today: today,
      ),
      isNull,
    );
  });
}
