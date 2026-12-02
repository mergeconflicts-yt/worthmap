@Tags(<String>['golden'])
library;

import 'package:contour/core/dates.dart';
import 'package:contour/design/design.dart';
import 'package:contour/features/home/x10_home.dart';
import 'package:contour/features/home/x11_close_month_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../features/home/fake_home_gateway.dart';
import 'golden_harness.dart';

void main() {
  for (final theme in <(String, ThemeData)>[
    ('dark', AppTheme.dark()),
    ('light', AppTheme.light()),
  ]) {
    for (final scale in goldenScales) {
      testWidgets('home first days ${theme.$1} ${scale}x', (tester) async {
        await loadContourFonts();
        await tester.binding.setSurfaceSize(
          Size(420, scale == 1.0 ? 3200 : 4400),
        );
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          goldenApp(
            theme: theme.$2,
            section: Section.home,
            textScale: scale,
            child: X10Home(
              gateway: FakeHomeGateway(summary: demoFirstDaysSummary),
              today: LocalDate(2026, 10, 2),
              onInbox: () {},
              onSettings: () {},
              onSpending: () {},
              onClose: () {},
              onSearch: () {},
            ),
          ),
        );
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(
            'screens_x11_home_first_days_${theme.$1}_${scale}x.png',
          ),
        );
      });

      testWidgets('close month sheet ${theme.$1} ${scale}x', (tester) async {
        await loadContourFonts();
        await tester.binding.setSurfaceSize(
          Size(420, scale == 1.0 ? 1100 : 1700),
        );
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          goldenApp(
            theme: theme.$2,
            section: Section.home,
            textScale: scale,
            child: Material(
              color: theme.$2.extension<ContourTokens>()!.surfacePage,
              child: Align(
                alignment: Alignment.bottomCenter,
                child: AppSheet(
                  title: 'Kept · September 2026',
                  semanticLabel: 'Kept · September 2026',
                  children: <Widget>[
                    X11CloseMonthSheet(
                      summary: demoFirstDaysSummary.monthSummary!,
                      closed: false,
                      onCloseMonth: () {},
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(
            'screens_x11_close_month_${theme.$1}_${scale}x.png',
          ),
        );
      });
    }
  }
}
