// X49 shares-from-work fixture for the goldens.
//
// NVDA, 20 shares a vest at $197.47, four Expected events in the next 12
// months, 80 unvested shares, $2,960 withheld on 2026 vests, 158 shares held
// and 17.0% of net worth. Synthetic data only.

import 'package:contour/app/equity_gateway.dart';
import 'package:contour/core/dates.dart';
import 'package:contour/core/money.dart';
import 'package:contour/core/percent.dart';
import 'package:decimal/decimal.dart';

EquityView equityGoldenView() => EquityView(
      grantId: 'grant',
      symbol: 'NVDA',
      name: 'NVIDIA Corporation',
      currency: 'USD',
      employer: 'NVIDIA',
      accountName: 'Employer plan',
      planKind: 'rsu',
      price: Money.fromMinor(19747, Currency.usd),
      unvestedShares: Decimal.parse('160'),
      upcoming: <EquityEventView>[
        EquityEventView(
          date: LocalDate(2026, 11, 15),
          isPurchase: false,
          shares: Decimal.parse('20'),
          value: Money.fromMinor(394940, Currency.usd),
        ),
        EquityEventView(
          date: LocalDate(2027, 2, 15),
          isPurchase: false,
          shares: Decimal.parse('20'),
          value: Money.fromMinor(394940, Currency.usd),
        ),
        EquityEventView(
          date: LocalDate(2027, 5, 15),
          isPurchase: false,
          shares: Decimal.parse('20'),
          value: Money.fromMinor(394940, Currency.usd),
        ),
        EquityEventView(
          date: LocalDate(2027, 8, 15),
          isPurchase: false,
          shares: Decimal.parse('20'),
          value: Money.fromMinor(394940, Currency.usd),
        ),
      ],
      expectedValue: Money.fromMinor(1579760, Currency.usd),
      taxWithheldMinor: 296000,
      taxYear: 2026,
      heldShares: Decimal.parse('158'),
      heldValue: Money.fromMinor(3120026, Currency.usd),
      ofNetWorth: Percent.fromPoints(Decimal.parse('17')),
    );
