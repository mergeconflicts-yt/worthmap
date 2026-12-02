@Tags(<String>['golden'])
library;

import 'package:contour/app/portfolio_gateway.dart';
import 'package:contour/design/design.dart';
import 'package:contour/features/investments/x44_holding.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../features/investments/holding_golden_view.dart';
import 'golden_harness.dart';

void main() {
  for (final theme in <(String, ThemeData)>[
    ('dark', AppTheme.dark()),
    ('light', AppTheme.light()),
  ]) {
    for (final scale in goldenScales) {
      testWidgets('holding ${theme.$1} ${scale}x', (tester) async {
        await loadContourFonts();
        await tester.binding.setSurfaceSize(
          Size(420, scale == 1.0 ? 2200 : 3400),
        );
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          goldenApp(
            theme: theme.$2,
            section: Section.wealth,
            textScale: scale,
            child: X44Holding(
              gateway: const UnavailableHoldingDetailGateway(),
              holdingId: 'h-nvda',
              onBack: () {},
              onAddEvent: (String accountId, String securityId) {},
              view: holdingGoldenView(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(
            'screens_x44_holding_${theme.$1}_${scale}x.png',
          ),
        );
      });
    }
  }
}
