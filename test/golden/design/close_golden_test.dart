@Tags(<String>['golden'])
library;

import 'package:contour/core/dates.dart';
import 'package:contour/core/money.dart';
import 'package:contour/core/percent.dart';
import 'package:contour/design/design.dart';
import 'package:contour/domain/month_close/month_close.dart';
import 'package:contour/features/plan/close_summary.dart';
import 'package:contour/features/plan/x70_close.dart';
import 'package:contour/features/plan/x71_summary.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_harness.dart';

final CloseScreenView _view = CloseScreenView(
  currencyCode: 'USD',
  saved: false,
  plan: planMonthClose(
    month: LocalDate(2026, 9, 1),
    statementsMissing: const <String>['Visa card'],
    statementsTotal: 4,
    inboxCount: 12,
    staleValues: const <String>['Pension'],
    openReimbursements: null,
    openTransfers: null,
    saved: false,
    skipped: const <CloseStepKind>{CloseStepKind.statements},
  ),
);

final MonthSummary _summary = MonthSummary(
  month: LocalDate(2026, 9, 1),
  currency: Currency.usd,
  moneyIn: Money.fromMinor(820000, Currency.usd),
  spent: Money.fromMinor(432000, Currency.usd),
  kept: Money.fromMinor(388000, Currency.usd),
  keptPercent: Percent.fromPoints(Decimal.parse('47.3')),
  previousKeptPercent: Percent.fromPoints(Decimal.fromInt(41)),
  trend: <KeptMonth>[
    for (final month in <int>[4, 5, 6, 7, 8, 9])
      KeptMonth(
        month: LocalDate(2026, month, 1),
        kept: Money.fromMinor(280000 + month * 15000, Currency.usd),
        moneyIn: Money.fromMinor(820000, Currency.usd),
      ),
  ],
  netWorth: Money.fromMinor(18233200, Currency.usd),
  netWorthChange: Money.fromMinor(171000, Currency.usd),
  limit: Money.fromMinor(520000, Currency.usd),
  largestCategory: SummaryCategory(
    name: 'Rent',
    spent: Money.fromMinor(180000, Currency.usd),
  ),
  feesAndInterest: null,
);

void main() {
  for (final theme in <(String, ThemeData)>[
    ('dark', AppTheme.dark()),
    ('light', AppTheme.light()),
  ]) {
    for (final scale in goldenScales) {
      Future<void> pump(WidgetTester tester, Widget child) async {
        await loadContourFonts();
        await tester.binding.setSurfaceSize(
          Size(420, scale == 1.0 ? 1800 : 2600),
        );
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          goldenApp(
            theme: theme.$2,
            section: Section.plan,
            textScale: scale,
            child: child,
          ),
        );
        await tester.pumpAndSettle();
      }

      testWidgets('month close ${theme.$1} ${scale}x', (tester) async {
        await pump(
          tester,
          X70Close(
            gateway: const UnavailableCloseScreenGateway(),
            onClose: () {},
            onSaved: () {},
            onOpenStep: (_) {},
            view: _view,
          ),
        );
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('screens_x70_close_${theme.$1}_${scale}x.png'),
        );
      });

      testWidgets('month summary ${theme.$1} ${scale}x', (tester) async {
        await pump(
          tester,
          X71Summary(
            gateway: const UnavailableCloseScreenGateway(),
            onClose: () {},
            onSaved: () {},
            view: _summary,
          ),
        );
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('screens_x71_summary_${theme.$1}_${scale}x.png'),
        );
      });
    }
  }
}
