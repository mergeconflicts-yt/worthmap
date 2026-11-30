// X49 (SPEC 6.6, 9.5; SCREENS X49): shares from work.
//
// The fixture follows the X49 reference: NVDA, 20 shares a vest at $197.47,
// four Expected events in the next 12 months, 80 unvested shares, $2,960
// withheld on 2026 vests and 158 shares held now.

import 'package:contour/app/equity_gateway.dart';
import 'package:contour/core/dates.dart';
import 'package:contour/core/money.dart';
import 'package:contour/core/percent.dart';
import 'package:contour/design/design.dart';
import 'package:contour/features/wealth/x49_shares_from_work.dart';
import 'package:contour/l10n/generated/app_localizations.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

EquityView _view({bool priceMissing = false}) => EquityView(
      grantId: 'g1',
      symbol: 'NVDA',
      name: 'NVIDIA Corporation',
      currency: 'USD',
      employer: 'NVIDIA',
      accountName: 'Employer plan',
      planKind: 'rsu',
      price: priceMissing ? null : Money.fromMinor(19747, Currency.usd),
      unvestedShares: Decimal.parse('80'),
      upcoming: <EquityEventView>[
        EquityEventView(
          date: LocalDate(2026, 11, 15),
          isPurchase: false,
          shares: Decimal.parse('20'),
          value: priceMissing ? null : Money.fromMinor(394940, Currency.usd),
        ),
        EquityEventView(
          date: LocalDate(2027, 2, 15),
          isPurchase: false,
          shares: Decimal.parse('20'),
          value: priceMissing ? null : Money.fromMinor(394940, Currency.usd),
        ),
        EquityEventView(
          date: LocalDate(2027, 5, 15),
          isPurchase: false,
          shares: Decimal.parse('20'),
          value: priceMissing ? null : Money.fromMinor(394940, Currency.usd),
        ),
        EquityEventView(
          date: LocalDate(2027, 8, 15),
          isPurchase: false,
          shares: Decimal.parse('20'),
          value: priceMissing ? null : Money.fromMinor(394940, Currency.usd),
        ),
      ],
      expectedValue:
          priceMissing ? null : Money.fromMinor(1579760, Currency.usd),
      taxWithheldMinor: 296000,
      taxYear: 2026,
      heldShares: Decimal.parse('158'),
      heldValue: priceMissing ? null : Money.fromMinor(3120026, Currency.usd),
      ofNetWorth: priceMissing ? null : Percent.fromPoints(Decimal.parse('17')),
    );

void main() {
  testWidgets('the Expected months, the shares and the facts show',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SectionScope(
          section: Section.wealth,
          child: X49SharesFromWork(
            gateway: const UnavailableEquityGateway(),
            onBack: () {},
            view: _view(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Shares from work'), findsOneWidget);
    expect(find.text('NVDA · employer plan · USD'), findsOneWidget);
    expect(find.text('15,798'), findsOneWidget);
    expect(find.textContaining('80 shares'), findsWidgets);
    expect(find.text('Coming'), findsOneWidget);
    expect(find.textContaining('Vest · 20 shares'), findsWidgets);
    expect(find.text('Unvested'), findsOneWidget);
    expect(find.text('80'), findsOneWidget);
    expect(find.text('Tax withheld'), findsOneWidget);
    expect(find.textContaining('2,960'), findsOneWidget);
    expect(find.text('Of net worth'), findsOneWidget);
    expect(find.text('17.0%'), findsOneWidget);
    expect(find.text('Confirm a vest'), findsOneWidget);
    expect(find.textContaining('158 shares held now'), findsOneWidget);
  });

  testWidgets('a missing price shows Missing, never zero', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SectionScope(
          section: Section.wealth,
          child: X49SharesFromWork(
            gateway: const UnavailableEquityGateway(),
            onBack: () {},
            view: _view(priceMissing: true),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Missing'), findsWidgets);
    expect(find.textContaining(r'$0'), findsNothing);
  });

  testWidgets('no grant is None recorded, not zero', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SectionScope(
          section: Section.wealth,
          child: X49SharesFromWork(
            gateway: const UnavailableEquityGateway(),
            onBack: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No grant recorded'), findsOneWidget);
  });
}
