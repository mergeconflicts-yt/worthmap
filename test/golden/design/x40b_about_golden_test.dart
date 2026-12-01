@Tags(<String>['golden'])
library;

import 'dart:async';

import 'package:contour/core/dates.dart';
import 'package:contour/core/money.dart';
import 'package:contour/core/percent.dart';
import 'package:contour/design/design.dart';
import 'package:contour/domain/numbers/net_worth_bridge.dart';
import 'package:contour/features/home/x40b_about.dart';
import 'package:contour/features/wealth/wealth_models.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_harness.dart';

WealthView _view() => WealthView(
      currencyCode: 'USD',
      today: LocalDate(2026, 10, 13),
      period: WealthPeriod.oneMonth,
      netWorthMinor: 18782200,
      changeMinor: 549000,
      changeShare: Percent.fromPoints(Decimal.parse('3.0')),
      points: const <WealthPoint>[],
      ownMinor: 19746200,
      oweMinor: 964000,
      ownTypes: const <WealthType>[
        WealthType(kind: WealthTypeKind.cash, amountMinor: 2145000, count: 2),
        WealthType(
          kind: WealthTypeKind.investments,
          amountMinor: 12980000,
          count: 1,
        ),
        WealthType(
          kind: WealthTypeKind.retirement,
          amountMinor: 2393400,
          count: 1,
        ),
        WealthType(kind: WealthTypeKind.car, amountMinor: 1200000, count: 1),
        WealthType(
          kind: WealthTypeKind.deposits,
          amountMinor: 1027800,
          count: 1,
        ),
      ],
      oweTypes: const <WealthType>[
        WealthType(kind: WealthTypeKind.card, amountMinor: 964000, count: 1),
      ],
      accountCount: 9,
      inboxCount: 0,
    );

void main() {
  for (final theme in <(String, ThemeData)>[
    ('dark', AppTheme.dark()),
    ('light', AppTheme.light()),
  ]) {
    for (final scale in goldenScales) {
      testWidgets('about net worth ${theme.$1} ${scale}x', (tester) async {
        await loadContourFonts();
        await tester.binding.setSurfaceSize(
          Size(420, scale == 1.0 ? 1500 : 2300),
        );
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          goldenApp(
            theme: theme.$2,
            section: Section.home,
            textScale: scale,
            child: Builder(
              builder: (BuildContext context) => Center(
                child: TextButton(
                  onPressed: () => unawaited(
                    showAboutNetWorthSheet(
                      context,
                      today: LocalDate(2026, 10, 13),
                      currencyCode: 'USD',
                      accountCount: 9,
                      view: _view(),
                      bridge: NetWorthBridgeAvailable(
                        NetWorthBridge(
                          opening: Money.fromMinor(18233200, Currency.usd),
                          closing: Money.fromMinor(18782200, Currency.usd),
                          kept: Money.fromMinor(426000, Currency.usd),
                          markets: Money.fromMinor(178000, Currency.usd),
                          currency: Money.fromMinor(-55000, Currency.usd),
                          values: Money.fromMinor(0, Currency.usd),
                        ),
                      ),
                    ),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(
            'screens_x40b_about_${theme.$1}_${scale}x.png',
          ),
        );
      });
    }
  }
}
