@Tags(<String>['golden'])
library;

import 'package:contour/app/portfolio_gateway.dart';
import 'package:contour/design/design.dart';
import 'package:contour/features/investments/x43_investments.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../features/investments/portfolio_golden_view.dart';
import 'golden_harness.dart';

void main() {
  for (final theme in <(String, ThemeData)>[
    ('dark', AppTheme.dark()),
    ('light', AppTheme.light()),
  ]) {
    for (final scale in goldenScales) {
      testWidgets('investments period ${theme.$1} ${scale}x', (tester) async {
        await loadContourFonts();
        await tester.binding.setSurfaceSize(
          Size(420, scale == 1.0 ? 1500 : 2300),
        );
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          goldenApp(
            theme: theme.$2,
            section: Section.wealth,
            textScale: scale,
            child: X43Investments(
              gateway: const UnavailablePortfolioGateway(),
              onBack: () {},
              onOpenPrices: () {},
              onAddEvent: () {},
              view: portfolioGoldenView(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('1M'));
        await tester.pumpAndSettle();

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(
            'screens_x43_period_${theme.$1}_${scale}x.png',
          ),
        );
      });
    }
  }
}
