// SPEC 4.8: the day-by-day cash balance for one paying account.
//
// The Appendix A values: Checking $6,450 on 13 Oct, the five payments before
// 1 Nov total $2,415 and leave $4,035 on 30 Oct (F14-A). Event-day balances
// only: no day without an event gets a point and no daily value is invented.

import 'package:contour/core/dates.dart';
import 'package:contour/core/money.dart';
import 'package:contour/domain/forecast/cash_forecast.dart';
import 'package:flutter_test/flutter_test.dart';

const Currency usd = Currency.usd;

Money dollars(int whole) => Money.fromMinor(whole * 100, usd);

CashEvent event(
  int month,
  int day,
  int whole, {
  String name = 'Event',
  bool estimated = false,
  bool positive = false,
}) =>
    CashEvent(
      date: LocalDate(2026, month, day),
      name: name,
      amount: dollars(positive ? whole : -whole),
      estimated: estimated,
    );

void main() {
  final from = LocalDate(2026, 10, 13);
  final to = LocalDate(2026, 11, 1);

  List<CashEvent> fivePayments() => <CashEvent>[
        event(10, 20, 45, name: 'Phone'),
        event(10, 22, 1240, name: 'Visa card'),
        event(10, 25, 500, name: 'VTI'),
        event(10, 28, 210, name: 'Health insurance'),
        event(10, 30, 420, name: 'Car loan'),
      ];

  test(r'the five payments leave $4,035 on 30 Oct', () {
    final forecast = projectCashFlow(
      opening: dollars(6450),
      events: fivePayments(),
      from: from,
      to: to,
      currency: usd,
    );

    expect(forecast.opening, dollars(6450));
    expect(
      <String>[for (final point in forecast.points) point.date.toString()],
      <String>[
        '2026-10-20',
        '2026-10-22',
        '2026-10-25',
        '2026-10-28',
        '2026-10-30',
      ],
    );
    expect(
      <int>[for (final point in forecast.points) point.balance!.minor],
      <int>[640500, 516500, 466500, 445500, 403500],
    );
    expect(forecast.lowest!.balance, dollars(4035));
    expect(forecast.lowest!.date, LocalDate(2026, 10, 30));
    expect(forecast.isMissing, isFalse);
  });

  test('a day without an event has no point', () {
    final forecast = projectCashFlow(
      opening: dollars(6450),
      events: fivePayments(),
      from: from,
      to: to,
      currency: usd,
    );
    expect(
      forecast.points.where((point) => point.date == LocalDate(2026, 10, 21)),
      isEmpty,
    );
  });

  test('two events on one day make one point with their sum', () {
    final forecast = projectCashFlow(
      opening: dollars(1000),
      events: <CashEvent>[
        event(10, 20, 45, name: 'Phone'),
        event(10, 20, 210, name: 'Health insurance'),
      ],
      from: from,
      to: to,
      currency: usd,
    );
    expect(forecast.points, hasLength(1));
    expect(forecast.points.single.change, dollars(-255));
    expect(forecast.points.single.balance, dollars(745));
    expect(forecast.points.single.events, hasLength(2));
  });

  test('income raises the balance and is marked estimated when it is', () {
    final forecast = projectCashFlow(
      opening: dollars(4035),
      events: <CashEvent>[
        CashEvent(
          date: LocalDate(2026, 11, 1),
          name: 'Salary',
          amount: dollars(8200),
          estimated: true,
        ),
      ],
      from: from,
      to: to,
      currency: usd,
    );
    expect(forecast.points.single.balance, dollars(12235));
    expect(forecast.points.single.estimated, isTrue);
    expect(forecast.lowest!.balance, dollars(4035));
    expect(forecast.lowest!.date, from);
  });

  test('a Missing amount makes every later balance Missing', () {
    final forecast = projectCashFlow(
      opening: dollars(6450),
      events: <CashEvent>[
        event(10, 20, 45, name: 'Phone'),
        CashEvent(
          date: LocalDate(2026, 10, 22),
          name: 'Visa card',
          amount: null,
        ),
        event(10, 25, 500, name: 'VTI'),
      ],
      from: from,
      to: to,
      currency: usd,
    );
    expect(forecast.points[0].balance, dollars(6405));
    expect(forecast.points[1].balance, isNull);
    expect(forecast.points[2].balance, isNull);
    expect(forecast.points[1].change, isNull);
    expect(forecast.lowest, isNull);
    expect(forecast.isMissing, isTrue);
  });

  test('a Missing opening balance makes the whole forecast Missing', () {
    final forecast = projectCashFlow(
      opening: null,
      events: fivePayments(),
      from: from,
      to: to,
      currency: usd,
    );
    expect(forecast.opening, isNull);
    expect(forecast.points, hasLength(5));
    expect(forecast.points.every((point) => point.balance == null), isTrue);
    expect(forecast.lowest, isNull);
  });

  test('an event in another currency cannot be applied', () {
    final forecast = projectCashFlow(
      opening: dollars(1000),
      events: <CashEvent>[
        CashEvent(
          date: LocalDate(2026, 10, 20),
          name: 'Foreign bill',
          amount: Money.fromMinor(-1000, Currency.eur),
        ),
      ],
      from: from,
      to: to,
      currency: usd,
    );
    expect(forecast.points.single.balance, isNull);
    expect(forecast.isMissing, isTrue);
  });

  test('events outside the window are ignored', () {
    final forecast = projectCashFlow(
      opening: dollars(1000),
      events: <CashEvent>[
        event(10, 12, 999, name: 'Yesterday'),
        event(10, 20, 45, name: 'Phone'),
        event(11, 2, 999, name: 'After the horizon'),
      ],
      from: from,
      to: to,
      currency: usd,
    );
    expect(forecast.points, hasLength(1));
    expect(forecast.points.single.date, LocalDate(2026, 10, 20));
    expect(forecast.points.single.balance, dollars(955));
  });

  test('unsorted events are put in date order', () {
    final forecast = projectCashFlow(
      opening: dollars(1000),
      events: <CashEvent>[
        event(10, 30, 420, name: 'Car loan'),
        event(10, 20, 45, name: 'Phone'),
      ],
      from: from,
      to: to,
      currency: usd,
    );
    expect(
      <String>[for (final point in forecast.points) point.date.toString()],
      <String>['2026-10-20', '2026-10-30'],
    );
    expect(forecast.points.last.balance, dollars(535));
  });

  test('the opening balance is the lowest when nothing lowers it', () {
    final forecast = projectCashFlow(
      opening: dollars(100),
      events: <CashEvent>[
        CashEvent(
          date: LocalDate(2026, 10, 20),
          name: 'Salary',
          amount: dollars(50),
        ),
      ],
      from: from,
      to: to,
      currency: usd,
    );
    expect(forecast.lowest!.date, from);
    expect(forecast.lowest!.balance, dollars(100));
  });

  test('a balance below zero keeps its date and amount', () {
    final forecast = projectCashFlow(
      opening: dollars(100),
      events: <CashEvent>[
        event(10, 20, 300, name: 'Rent'),
      ],
      from: from,
      to: to,
      currency: usd,
    );
    expect(forecast.lowest!.balance, dollars(-200));
    expect(forecast.lowest!.date, LocalDate(2026, 10, 20));
  });

  test('a missing day with no events inside the window is empty', () {
    final forecast = projectCashFlow(
      opening: dollars(100),
      events: const <CashEvent>[],
      from: from,
      to: to,
      currency: usd,
    );
    expect(forecast.points, isEmpty);
    expect(forecast.lowest!.balance, dollars(100));
    expect(forecast.lowest!.date, from);
  });
}
