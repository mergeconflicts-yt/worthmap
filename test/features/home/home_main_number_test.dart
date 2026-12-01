// P4-18 (SPEC 4.4; SCREENS X13): the Home main number and its store.
import 'dart:io';

import 'package:contour/core/dates.dart';
import 'package:contour/features/home/home_main_number.dart';
import 'package:contour/features/home/home_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the default is net worth', () {
    expect(defaultHomeMainNumber, HomeMainNumber.netWorth);
    expect(HomeMainNumber.byName('cash'), HomeMainNumber.cash);
    expect(HomeMainNumber.byName('unknown'), isNull);
    expect(HomeMainNumber.byName(null), isNull);
  });

  test('the store keeps the choice and ignores unknown text', () async {
    final directory = await Directory.systemTemp.createTemp('contour-x13');
    addTearDown(() => directory.delete(recursive: true));
    final store = HomeMainNumberStore.at(directory.path);

    expect(store.read(), isNull);
    await store.write(HomeMainNumber.spentThisMonth);
    expect(store.read(), HomeMainNumber.spentThisMonth);

    await File('${directory.path}/home-main-number').writeAsString('junk');
    expect(store.read(), isNull, reason: 'unknown text is not a default');
  });

  test('due is the sum of the negative upcoming amounts', () {
    final summary = _summary(
      cash: 2145000,
      upcoming: <HomeUpcomingItem>[
        HomeUpcomingItem(
          date: LocalDate(2026, 10, 20),
          name: 'Phone',
          amountMinor: -4500,
          currencyCode: 'USD',
          kind: 'bill',
        ),
        HomeUpcomingItem(
          date: LocalDate(2026, 10, 25),
          name: 'Salary',
          amountMinor: 820000,
          currencyCode: 'USD',
          kind: 'income',
        ),
      ],
    );

    expect(homeDueMinor(summary), -4500, reason: 'money in is not due');
    expect(homeAvailableMinor(summary), 2140500);
  });

  test('a Missing amount makes due and available Missing, never a number', () {
    final summary = _summary(
      cash: 2145000,
      upcoming: <HomeUpcomingItem>[
        HomeUpcomingItem(
          date: LocalDate(2026, 10, 20),
          name: 'Phone',
          amountMinor: null,
          currencyCode: 'USD',
          kind: 'bill',
        ),
      ],
    );

    expect(homeDueMinor(summary), isNull);
    expect(homeAvailableMinor(summary), isNull);
  });
}

HomeSummary _summary({
  required int cash,
  required List<HomeUpcomingItem> upcoming,
}) {
  return HomeSummary(
    currencyCode: 'USD',
    month: LocalDate(2026, 10, 1),
    monthDay: 13,
    monthDays: 31,
    inboxCount: 0,
    repeatingCount: 0,
    accountCount: 1,
    cashMinor: cash,
    netWorthSeries: const <HomeSeriesPoint>[],
    upcoming: upcoming,
  );
}
