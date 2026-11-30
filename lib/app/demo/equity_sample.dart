// P4-09 (SPEC 9.5; SCREENS X49): the synthetic shares-from-work demo grant.
//
// One RSU grant on the Acme Corporation stock: a quarterly schedule, two
// confirmed vests with withholding in this year and one passed date that waits
// for a confirmation. The future vests are Expected and never owned. Synthetic
// data only (PF-01).
//
// The grant sits on the demo brokerage account, as the specification puts
// employer shares inside a brokerage. No holding is created: unvested shares
// are never owned.

import '../../core/dates.dart';
import '../../data/repositories/equity.dart';
import '../../data/repositories/investments.dart';
import '../../data/repositories/prices.dart';
import '../../data/repositories/write_plan.dart';
import '../../domain/periods/period_math.dart';

final class EquitySample {
  const EquitySample._();

  /// The demo security symbol and its price at today's local quote.
  static const String symbol = 'ACME';
  static const String todayPrice = '250.00';

  static Future<void> seed({
    required InvestmentRepository investments,
    required PriceRepository prices,
    required EquityRepository equity,
    required String brokerageId,
    required String Function() newId,
    required LocalDate today,
    required Future<void> Function(
      WritePlan plan,
      String commandType,
      String formType,
      String resultJson,
    ) run,
  }) async {
    Future<void> write(WritePlan plan, String type) => run(
          plan,
          'equity.seed',
          type,
          '{"v":1}',
        );

    final securityId = newId();
    await write(
      investments.planCreateSecurity(
        id: securityId,
        symbol: symbol,
        exchange: 'US',
        name: 'Acme Corporation',
        currency: 'USD',
        type: 'stock',
        assetClass: 'stocks',
      ),
      'investment',
    );

    final yesterday = addDays(today, -1).toString();
    final todayText = today.toString();
    for (final quote in <(String, String)>[
      (yesterday, '248.10'),
      (todayText, todayPrice),
    ]) {
      await write(
        prices.planSaveManualQuote(
          id: newId(),
          securityId: securityId,
          date: quote.$1,
          priceDecimal: quote.$2,
          currency: 'USD',
        ),
        'price',
      );
    }

    // Quarterly slots on the first of the month: two confirmed vests, one
    // passed date that waits for a confirmation, four in the next 12 months.
    final base = LocalDate(today.year, today.month, 1);
    LocalDate slot(int months) => addMonths(base, months);
    final grantId = newId();
    await write(
      equity.planCreateGrant(
        id: grantId,
        accountId: brokerageId,
        employer: 'Acme Corporation',
        securityId: securityId,
        type: 'rsu',
        grantDate: slot(-7).toString(),
        totalSharesDecimal: '140',
      ),
      'equityGrant',
    );
    final scheduleId = newId();
    await write(
      equity.planCreateSchedule(
        id: scheduleId,
        grantId: grantId,
        rrule: 'FREQ=MONTHLY;INTERVAL=3;BYMONTHDAY=1',
        sharesPerEventDecimal: '20',
        firstDate: slot(-7).toString(),
        lastDate: slot(11).toString(),
        taxWithholdingMethod: 'sellToCover',
      ),
      'vestSchedule',
    );

    Future<void> event({
      required String id,
      required LocalDate date,
      required String status,
    }) =>
        write(
          equity.planCreateEvent(
            id: id,
            grantId: grantId,
            date: date.toString(),
            sharesExpectedDecimal: '20',
            currency: 'USD',
            status: status,
          ),
          'vestEvent',
        );

    // Two confirmed vests this year: 4 of 20 shares sold for tax.
    for (final months in <int>[-7, -4]) {
      final eventId = newId();
      await event(id: eventId, date: slot(months), status: 'upcoming');
      await write(
        equity.planConfirmEvent(
          id: eventId,
          grantId: grantId,
          date: slot(months).toString(),
          sharesReceivedDecimal: '20',
          sharesSoldForTaxDecimal: '4',
          taxWithheldMinor: 100000,
        ),
        'vestEvent',
      );
    }

    // A passed date with no confirmation gets its item from the generator in
    // the demo composition. The future slots stay Expected.
  }
}
